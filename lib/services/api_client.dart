import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../models/account.dart';
import '../models/domain.dart';
import '../models/mail_session.dart';
import '../models/message.dart';
import 'api_exception.dart';
import '../utils/gmail_variations.dart';
import 'fallback_mail_client.dart';
import 'gmail_client.dart';

export 'api_exception.dart';

/// Reads and manages disposable inboxes.
///
/// Inboxes are created on the primary service, and on the fallback service
/// when the primary one cannot provide an address. Callers do not need to know
/// which of the two serves the current inbox.
class ApiClient {
  static const _pageSize = 30;
  static const _maxPages = 4;

  final http.Client _httpClient;
  final String _baseUrl;
  final FallbackMailClient _fallback;
  final GmailClient _gmail;
  final Random _random = Random.secure();

  MailSession? _session;
  String? _authToken;

  /// Tokens renewed since the app started, by inbox id.
  final Map<String, String> _renewedTokens = {};

  ApiClient({http.Client? httpClient, String? baseUrl})
      : this._(httpClient ?? http.Client(), baseUrl ?? AppConfig.baseUrl);

  ApiClient._(this._httpClient, this._baseUrl)
      : _fallback = FallbackMailClient(_httpClient),
        _gmail = GmailClient(_httpClient);

  /// Selects the inbox that message requests operate on.
  void useSession(MailSession? session) {
    _session = session;
    _authToken = _renewedTokens[session?.id] ?? session?.token;
  }

  /// Sets the authentication token for API requests
  void setAuthToken(String? token) => _authToken = token;

  /// Gets the current authentication token
  String? get authToken => _authToken;

  MailSession? get _fallbackSession =>
      _session?.provider == MailProvider.fallback ? _session : null;

  MailSession? get _gmailSession =>
      _session?.provider == MailProvider.gmail ? _session : null;

  /// Creates a temporary Gmail address with the user's own API key.
  Future<MailSession> createGmailInbox(GmailStyle style) =>
      _gmail.createInbox(style);

  /// Creates an inbox, optionally with a chosen [username].
  Future<MailSession> createInbox({String? username}) async {
    // The primary service does not allow requests from web pages.
    if (!kIsWeb) {
      try {
        return await _createPrimaryInbox(username)
            .timeout(AppConfig.primaryCreateTimeout);
      } on ApiException catch (e) {
        // The chosen name is taken or not allowed; that is for the user to fix.
        if (username != null && e.statusCode == 422) {
          throw const ApiException(
            'That name is not available. Try another one.',
            422,
          );
        }
      } on TimeoutException {
        // Use the fallback below.
      }
    }
    // Anyone who knows a fallback address can read it, so random names are long.
    return _fallback.createInbox(username ?? _randomUsername(16));
  }

  Future<MailSession> _createPrimaryInbox(String? username) async {
    final address = await _newAddress(username);
    final password = generateRandomPassword();
    final account = await createAccount(address, password);
    final token = await _requestToken(address, password);
    return MailSession(
      provider: MailProvider.primary,
      account: account,
      password: password,
      token: token,
    );
  }

  /// Gets all available domains
  Future<List<Domain>> getDomains() async {
    final data = _decode(await _makeRequest('GET', '/domains', retry: false));
    return _members(data)
        .map(Domain.fromJson)
        .where((domain) => domain.domain.isNotEmpty)
        .toList();
  }

  /// Creates a new temporary email account
  Future<Account> createAccount(String address, String password) async {
    final response = await _makeRequest(
      'POST',
      '/accounts',
      body: json.encode({'address': address, 'password': password}),
      // Retrying after a lost response would report the address as taken.
      retry: false,
    );
    return Account.fromJson(_object(_decode(response)));
  }

  /// Authenticates and stores the JWT token for future requests
  Future<String> authenticate(String address, String password) async {
    final token = await _requestToken(address, password);
    setAuthToken(token);
    return token;
  }

  Future<String> _requestToken(String address, String password) async {
    final http.Response response;
    try {
      response = await _makeRequest(
        'POST',
        '/token',
        body: json.encode({'address': address, 'password': password}),
      );
    } on ApiException catch (e) {
      if (e.statusCode == 401 || e.statusCode == 404) {
        throw const ApiException(
          'This inbox no longer exists. Create a new one.',
          401,
        );
      }
      rethrow;
    }
    final token = _object(_decode(response))['token'];
    if (token is! String || token.isEmpty) {
      throw const ApiException('The mail service sent an invalid response.');
    }
    return token;
  }

  /// Gets all messages in the current inbox
  Future<List<Message>> getMessages() async {
    final fallback = _fallbackSession;
    if (fallback != null) return _fallback.getMessages(fallback);
    final gmail = _gmailSession;
    if (gmail != null) return _gmail.getMessages(gmail);

    final messages = <String, Message>{};
    for (var page = 1; page <= _maxPages; page++) {
      final data = _decode(await _authorized('GET', '/messages?page=$page'));
      final items = _members(data);
      for (final item in items) {
        final message = Message.fromJson(item);
        if (message.id.isNotEmpty && !message.isDeleted) {
          messages[message.id] = message;
        }
      }
      if (items.length < _pageSize) break;
    }
    return messages.values.toList();
  }

  /// Gets the newest messages of [inbox], which need not be the current one
  Future<List<Message>> getRecentMessages(MailSession inbox) async {
    if (inbox.provider == MailProvider.fallback) {
      return _fallback.getMessages(inbox);
    }
    if (inbox.provider == MailProvider.gmail) return _gmail.getMessages(inbox);
    final response =
        await _authorized('GET', '/messages?page=1', inbox: inbox);
    return [
      for (final item in _members(_decode(response)))
        if (Message.fromJson(item) case final message when !message.isDeleted)
          message,
    ];
  }

  /// Gets a specific message by ID, including its full body
  Future<Message> getMessage(String messageId) async {
    final fallback = _fallbackSession;
    if (fallback != null) return _fallback.getMessage(fallback, messageId);
    final gmail = _gmailSession;
    if (gmail != null) return _gmail.getMessage(gmail, messageId);

    final response = await _authorized('GET', '/messages/$messageId');
    return Message.fromJson(_object(_decode(response)));
  }

  /// Marks a message as seen
  Future<void> markMessageAsSeen(String messageId) async {
    // The fallback service does this itself when a message is fetched.
    if (_fallbackSession != null) return;
    final gmail = _gmailSession;
    if (gmail != null) return _gmail.markMessageAsSeen(gmail, messageId);
    await _authorized(
      'PATCH',
      '/messages/$messageId',
      body: json.encode({'seen': true}),
    );
  }

  /// Deletes a message
  Future<void> deleteMessage(String messageId) async {
    final fallback = _fallbackSession;
    if (fallback != null) return _fallback.deleteMessage(fallback, messageId);
    final gmail = _gmailSession;
    if (gmail != null) return _gmail.deleteMessage(gmail, messageId);
    try {
      await _authorized('DELETE', '/messages/$messageId');
    } on ApiException catch (e) {
      if (e.statusCode != 404) rethrow; // Already gone.
    }
  }

  /// Downloads an attachment of a message in the current inbox
  Future<Uint8List> downloadAttachment(MessageAttachment attachment) async {
    if (!attachment.downloadUrl.startsWith('/')) {
      throw const ApiException('This attachment cannot be downloaded.');
    }
    final response = await _authorized(
      'GET',
      attachment.downloadUrl,
      timeout: const Duration(minutes: 2),
    );
    return response.bodyBytes;
  }

  /// Deletes [session] on the server, which need not be the current inbox
  Future<void> deleteInbox(MailSession session) async {
    if (session.provider == MailProvider.fallback) {
      return _fallback.deleteInbox(session);
    }
    if (session.provider == MailProvider.gmail) {
      return _gmail.deleteInbox(session);
    }
    try {
      await _authorized('DELETE', '/accounts/${session.id}', inbox: session);
    } on ApiException catch (e) {
      // An expired token is renewed first, so these mean the inbox is gone.
      if (e.statusCode != 401 && e.statusCode != 404) rethrow;
    }
  }

  /// Sends a request for [inbox], by default the current one, renewing an
  /// expired token once.
  Future<http.Response> _authorized(
    String method,
    String endpoint, {
    String? body,
    MailSession? inbox,
    Duration timeout = AppConfig.timeoutDuration,
  }) async {
    final session = inbox ?? _session;
    try {
      return await _makeRequest(
        method,
        endpoint,
        body: body,
        token: identical(session, _session)
            ? _authToken
            : _renewedTokens[session?.id] ?? session?.token,
        timeout: timeout,
      );
    } on ApiException catch (e) {
      if (e.statusCode != 401 || session == null) rethrow;
    }

    final token = await _requestToken(session.address, session.password);
    _renewedTokens[session.id] = token;
    // The user may have switched inboxes while the token was requested.
    if (identical(session, _session)) _authToken = token;
    return _makeRequest(
      method,
      endpoint,
      body: body,
      token: token,
      timeout: timeout,
    );
  }

  /// Makes an HTTP request, retrying rate limits and server failures.
  Future<http.Response> _makeRequest(
    String method,
    String endpoint, {
    String? body,
    String? token,
    bool retry = true,
    Duration timeout = AppConfig.timeoutDuration,
  }) async {
    final uri = Uri.parse('$_baseUrl$endpoint');
    final headers = {
      'Accept': 'application/json',
      if (body != null)
        'Content-Type': method == 'PATCH'
            ? 'application/merge-patch+json'
            : 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };

    for (var attempt = 0;; attempt++) {
      final http.Response response;
      try {
        response = await switch (method) {
          'GET' => _httpClient.get(uri, headers: headers),
          'POST' => _httpClient.post(uri, headers: headers, body: body),
          'PATCH' => _httpClient.patch(uri, headers: headers, body: body),
          'DELETE' => _httpClient.delete(uri, headers: headers),
          _ => throw ArgumentError.value(method, 'method'),
        }
            .timeout(timeout);
      } on TimeoutException {
        throw const ApiException('The request timed out. Please try again.');
      } on ArgumentError {
        rethrow;
      } catch (_) {
        throw const ApiException(
          'Could not reach the mail service. Check your connection.',
        );
      }

      final status = response.statusCode;
      if (status >= 200 && status < 300) return response;

      final isTransient = status == 429 || status >= 500;
      if (isTransient && retry && attempt < AppConfig.maxRetryAttempts) {
        await Future<void>.delayed(
          AppConfig.initialBackoff * pow(AppConfig.backoffMultiplier, attempt),
        );
        continue;
      }
      throw ApiException(_errorMessage(response), status);
    }
  }

  static String _errorMessage(http.Response response) {
    final status = response.statusCode;
    if (status == 429) return 'Too many requests. Wait a moment and try again.';
    if (status >= 500) return 'The mail service is unavailable right now.';
    try {
      final data = json.decode(utf8.decode(response.bodyBytes));
      if (data is Map) {
        final detail = data['detail'] ?? data['message'];
        if (detail is String && detail.isNotEmpty) return detail;
      }
    } on FormatException {
      // Fall through to the generic message.
    }
    return 'The request failed (HTTP $status).';
  }

  static dynamic _decode(http.Response response) {
    try {
      return json.decode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw const ApiException('The mail service sent an invalid response.');
    }
  }

  static Map<String, dynamic> _object(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    throw const ApiException('The mail service sent an invalid response.');
  }

  /// Items of a collection, sent as a plain list or a Hydra collection.
  static List<Map<String, dynamic>> _members(dynamic data) {
    final items = data is Map ? data['hydra:member'] ?? const [] : data;
    if (items is! List) {
      throw const ApiException('The mail service sent an invalid response.');
    }
    return items.whereType<Map<String, dynamic>>().toList();
  }

  /// Generates a random email address using available domains
  Future<String> generateRandomEmail() => _newAddress(null);

  Future<String> _newAddress(String? username) async {
    final domains = (await getDomains())
        .where((domain) => domain.isActive && !domain.isPrivate)
        .toList();
    if (domains.isEmpty) {
      throw const ApiException('No email domains are available right now.');
    }
    final domain = domains[_random.nextInt(domains.length)].domain;
    return '${username ?? _randomUsername(8 + _random.nextInt(5))}@$domain';
  }

  String _randomUsername(int length) =>
      _randomString('abcdefghijklmnopqrstuvwxyz0123456789', length);

  /// Generates a random password
  String generateRandomPassword() => _randomString(
        r'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!@#$%^&*',
        16,
      );

  String _randomString(String chars, int length) => String.fromCharCodes([
        for (var i = 0; i < length; i++)
          chars.codeUnitAt(_random.nextInt(chars.length)),
      ]);

  /// Disposes of the HTTP client
  void dispose() => _httpClient.close();
}
