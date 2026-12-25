import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../models/account.dart';
import '../models/mail_session.dart';
import '../models/message.dart';
import '../utils/text_tools.dart';
import 'api_exception.dart';

/// Client for the backup mail service, used when the primary one has no
/// domains available or cannot be reached.
class FallbackMailClient {
  final http.Client _httpClient;

  /// Server-side session tokens by inbox id. They expire, and are re-created
  /// from the user name on demand.
  final Map<String, String> _tokens = {};

  FallbackMailClient(this._httpClient);

  Future<MailSession> createInbox(String username) async {
    final data = await _claim(username);
    final address = data['email_addr'].toString();
    final now = DateTime.now();
    final id = 'fb-$address';
    _tokens[id] = data['sid_token'].toString();
    return MailSession(
      provider: MailProvider.fallback,
      token: _tokens[id],
      account: Account(
        id: id,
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
    final data = await _withSession(
      session,
      {'f': 'get_email_list', 'offset': '0'},
      (data) => data['list'] is List,
    );
    return (data['list'] as List)
        .whereType<Map>()
        // The service seeds every inbox with an undated greeting.
        .where((item) => _seconds(item['mail_timestamp']) > 0)
        .map((item) => _toMessage(session, item))
        .toList();
  }

  Future<Message> getMessage(MailSession session, String messageId) async {
    final data = await _withSession(
      session,
      {'f': 'fetch_email', 'email_id': messageId},
      (data) => data.containsKey('mail_id'),
    );
    return _toMessage(session, data, full: true);
  }

  Future<void> deleteMessage(MailSession session, String messageId) async {
    await _withSession(
      session,
      {'f': 'del_email', 'email_ids[]': messageId},
      (data) => data.containsKey('deleted_ids'),
    );
  }

  Future<void> deleteInbox(MailSession session) async {
    final token = _tokens.remove(session.id) ?? session.token;
    if (token == null) return;
    await _get({
      'f': 'forget_me',
      'email_addr': session.address,
      'sid_token': token,
    });
  }

  /// Runs a request, re-creating the server-side session once if it expired.
  Future<Map<String, dynamic>> _withSession(
    MailSession session,
    Map<String, String> query,
    bool Function(Map<String, dynamic>) isValid,
  ) async {
    final token = _tokens[session.id] ?? session.token;
    if (token != null) {
      final data = await _get({...query, 'sid_token': token});
      if (data is Map<String, dynamic> && isValid(data)) return data;
    }

    final claimed = await _claim(session.account.username);
    final renewed = claimed['sid_token'].toString();
    _tokens[session.id] = renewed;
    final data = await _get({...query, 'sid_token': renewed});
    if (data is Map<String, dynamic> && isValid(data)) return data;
    throw const ApiException('This message is no longer available.', 404);
  }

  Future<Map<String, dynamic>> _claim(String username) async {
    final data = await _get({
      'f': 'set_email_user',
      'email_user': username,
      'lang': 'en',
    });
    if (data is Map<String, dynamic> &&
        data['email_addr'].toString().contains('@') &&
        data['sid_token'] is String) {
      return data;
    }
    throw const ApiException('The mail service is unavailable right now.');
  }

  Future<dynamic> _get(Map<String, String> query) async {
    final uri =
        Uri.parse(AppConfig.fallbackBaseUrl).replace(queryParameters: query);
    http.Response? response;
    // Every call is safe to repeat, so one hiccup does not reach the user.
    for (var attempt = 0; attempt < 2; attempt++) {
      if (attempt > 0) await Future<void>.delayed(AppConfig.initialBackoff);
      try {
        response =
            await _httpClient.get(uri).timeout(AppConfig.timeoutDuration);
        if (response.statusCode < 500) break;
      } catch (_) {
        // Try again, then report below.
      }
    }
    if (response == null) {
      throw const ApiException(
        'Could not reach the mail service. Check your connection.',
      );
    }
    if (response.statusCode != 200) {
      throw ApiException(
        'The mail service is unavailable right now.',
        response.statusCode,
      );
    }
    try {
      return json.decode(utf8.decode(response.bodyBytes, allowMalformed: true));
    } on FormatException {
      throw const ApiException('The mail service sent an invalid response.');
    }
  }

  static int _seconds(dynamic value) =>
      int.tryParse(value?.toString() ?? '') ?? 0;

  static Message _toMessage(
    MailSession session,
    Map<dynamic, dynamic> json, {
    bool full = false,
  }) {
    final date = DateTime.fromMillisecondsSinceEpoch(
      _seconds(json['mail_timestamp']) * 1000,
    );
    final subject = decodeEntities(json['mail_subject']?.toString() ?? '');
    return Message(
      id: json['mail_id'].toString(),
      accountId: session.id,
      msgid: json['ref_mid']?.toString() ?? '',
      from: MessageAddress(
        address: decodeEntities(json['mail_from']?.toString() ?? ''),
      ),
      to: [MessageAddress(address: session.address)],
      cc: const [],
      bcc: const [],
      subject: subject.isEmpty ? '(No subject)' : subject,
      seen: json['mail_read'].toString() == '1',
      flagged: false,
      isDeleted: false,
      verifications: const [],
      retention: true,
      retentionDate: date.add(const Duration(hours: 1)),
      intro: decodeEntities(json['mail_excerpt']?.toString() ?? ''),
      text: '',
      html: full ? json['mail_body']?.toString() ?? '' : '',
      hasAttachments: false,
      attachments: const [],
      size: _seconds(json['size'] ?? json['mail_size']),
      downloadUrl: '',
      createdAt: date,
      updatedAt: date,
    );
  }
}
