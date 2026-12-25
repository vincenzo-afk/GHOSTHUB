import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../models/account.dart';
import '../models/mail_session.dart';
import '../models/message.dart';
import '../utils/gmail_variations.dart';
import '../utils/text_tools.dart';
import 'api_exception.dart';
import 'storage_service.dart';

/// Client for temporary Gmail addresses, used with the user's own API key.
///
/// The service cannot mark or delete messages and gives every message a new id
/// in each response. Both are made up for here: messages get an id derived from
/// their content, and read and deleted ones are remembered on the device.
class GmailClient {
  static const _maxRemembered = 300;

  final http.Client _httpClient;

  /// The latest id the service gave a message, by [_key].
  final Map<String, String> _remoteIds = {};

  Future<(Set<String> seen, Set<String> deleted)>? _marks;

  GmailClient(this._httpClient);

  static String _key(MailSession session, String messageId) =>
      '${session.address}\n$messageId';

  Future<MailSession> createInbox(GmailStyle style) async {
    final data = await _request(
      'POST',
      '/generate-email',
      body: {
        'options': [style == GmailStyle.plus ? 2 : 3],
      },
    );
    final address = data is Map ? data['email']?.toString() ?? '' : '';
    if (!address.contains('@')) {
      throw const ApiException('The Gmail service sent an invalid response.');
    }
    final now = DateTime.now();
    return MailSession(
      provider: MailProvider.gmail,
      account: Account(
        id: 'gm-$address',
        address: address,
        quota: 0,
        used: 0,
        isDisabled: false,
        isDeleted: false,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  Future<List<Message>> getMessages(MailSession session) async {
    final data = await _request(
      'POST',
      '/inbox',
      body: {'email': session.address, 'limit': 20},
    );
    if (data is! List) {
      throw const ApiException('The Gmail service sent an invalid response.');
    }
    final (seen, deleted) = await _loadMarks();
    final messages = <Message>[];
    for (final item in data.whereType<Map>()) {
      final id = '${item['date']}|${item['from']}|${item['subject']}';
      final key = _key(session, id);
      _remoteIds[key] = item['id'].toString();
      if (deleted.contains(key)) continue;
      messages.add(_toMessage(session, id, item, seen: seen.contains(key)));
    }
    return messages;
  }

  Future<Message> getMessage(MailSession session, String messageId) async {
    final key = _key(session, messageId);
    final known = _remoteIds[key];
    if (known == null) await getMessages(session);
    dynamic data;
    try {
      data = await _fetch(_remoteIds[key]);
    } on ApiException catch (e) {
      // An id from an earlier response may have expired.
      if (known == null || (e.statusCode ?? 0) < 500) rethrow;
      await getMessages(session);
      data = await _fetch(_remoteIds[key]);
    }
    if (data is! Map) {
      throw const ApiException('The Gmail service sent an invalid response.');
    }
    return _toMessage(session, messageId, data, seen: true);
  }

  Future<dynamic> _fetch(String? remoteId) {
    if (remoteId == null) {
      throw const ApiException('This message is no longer available.', 404);
    }
    return _request('GET', '/messageid', query: {'id': remoteId});
  }

  Future<void> markMessageAsSeen(MailSession session, String messageId) async {
    final (seen, _) = await _loadMarks();
    if (seen.add(_key(session, messageId))) await _storeMarks();
  }

  Future<void> deleteMessage(MailSession session, String messageId) async {
    final (_, deleted) = await _loadMarks();
    if (deleted.add(_key(session, messageId))) await _storeMarks();
  }

  /// Forgets what is stored about an inbox. The service has nothing to delete.
  Future<void> deleteInbox(MailSession session) async {
    final (seen, deleted) = await _loadMarks();
    bool isOfInbox(String key) => key.startsWith('${session.address}\n');
    seen.removeWhere(isOfInbox);
    deleted.removeWhere(isOfInbox);
    _remoteIds.removeWhere((key, _) => isOfInbox(key));
    await _storeMarks();
  }

  Future<(Set<String>, Set<String>)> _loadMarks() => _marks ??= () async {
        try {
          final (seen, deleted) = await StorageService.getGmailMarks();
          return ({...seen}, {...deleted});
        } catch (_) {
          return (<String>{}, <String>{});
        }
      }();

  Future<void> _storeMarks() async {
    final (seen, deleted) = await _loadMarks();
    for (final keys in [seen, deleted]) {
      while (keys.length > _maxRemembered) {
        keys.remove(keys.first);
      }
    }
    try {
      await StorageService.storeGmailMarks(seen, deleted);
    } catch (_) {
      // They still apply until the app closes.
    }
  }

  /// Requests are never repeated on their own, because each one counts towards
  /// the daily limit of the user's plan.
  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    final key = await StorageService.getApiKey(AppConfig.gmailKeyKey);
    if (key == null || key.isEmpty) {
      throw const ApiException('Add your Gmail API key in the settings first.');
    }
    final uri = Uri.https(AppConfig.gmailHost, path, query);
    final headers = {
      'x-rapidapi-key': key,
      'x-rapidapi-host': AppConfig.gmailHost,
      if (body != null) 'Content-Type': 'application/json',
    };

    final http.Response response;
    try {
      response = await (method == 'POST'
              ? _httpClient.post(uri, headers: headers, body: json.encode(body))
              : _httpClient.get(uri, headers: headers))
          .timeout(AppConfig.timeoutDuration);
    } catch (_) {
      throw const ApiException(
        'Could not reach the Gmail service. Check your connection.',
      );
    }
    final status = response.statusCode;
    if (status != 200) {
      throw ApiException(
        switch (status) {
          401 || 403 => 'Your Gmail API key was not accepted. Check the key '
              'and that it is subscribed to Gmailnator.',
          429 => 'Your Gmail plan allows no more requests right now. '
              'Try again later.',
          _ => 'The Gmail service is unavailable right now.',
        },
        status,
      );
    }
    try {
      return json.decode(utf8.decode(response.bodyBytes, allowMalformed: true));
    } on FormatException {
      throw const ApiException('The Gmail service sent an invalid response.');
    }
  }

  static final _namedAddress = RegExp(r'^\s*"?(.*?)"?\s*<([^<>]+)>\s*$');

  static Message _toMessage(
    MailSession session,
    String id,
    Map<dynamic, dynamic> json, {
    required bool seen,
  }) {
    final date = DateTime.fromMillisecondsSinceEpoch(
      (int.tryParse('${json['date']}') ?? 0) * 1000,
    );
    final sender = decodeEntities(json['from']?.toString() ?? '');
    final named = _namedAddress.firstMatch(sender);
    return Message.fromJson({
      'id': id,
      'accountId': session.id,
      'from': {
        'address': named?[2] ?? sender,
        'name': named?[1],
      },
      'to': [
        {'address': session.address},
      ],
      'subject': decodeEntities(json['subject']?.toString() ?? ''),
      'seen': seen,
      'html': json['content'],
      'createdAt': date,
      'updatedAt': date,
    });
  }
}
