import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import '../models/account.dart';
import '../models/domain.dart';
import '../models/message.dart';

/// Exception thrown when API requests fail
class ApiException implements Exception {
  final String message;
  final int? statusCode;

  const ApiException(this.message, [this.statusCode]);

  @override
  String toString() =>
      'ApiException: $message${statusCode != null ? ' (Status: $statusCode)' : ''}';
}

/// Client for interacting with the mail.tm API
class ApiClient {
  final http.Client _httpClient;
  final String _baseUrl;
  String? _authToken;

  ApiClient({http.Client? httpClient, String? baseUrl})
      : _httpClient = httpClient ?? http.Client(),
        _baseUrl = baseUrl ?? AppConfig.baseUrl;

  /// Sets the authentication token for API requests
  void setAuthToken(String? token) {
    _authToken = token;
  }

  /// Gets the current authentication token
  String? get authToken => _authToken;

  /// Gets all available domains
  Future<List<Domain>> getDomains() async {
    try {
      final response = await _makeRequest('GET', '/domains');
      final data = json.decode(response.body);

      // Log the raw response for debugging
      print('Domains API Response: $data');

      List<dynamic> domainsList;

      if (data is List) {
        // Direct array response
        domainsList = data;
      } else if (data is Map<String, dynamic> && data['hydra:member'] is List) {
        // Hydra collection response
        domainsList = data['hydra:member'] as List;
      } else {
        throw ApiException(
            'Invalid response format: expected either a JSON array or an object with hydra:member array. '
            'Got: ${data.runtimeType}');
      }

      // Convert and validate each domain
      final domains =
          domainsList.where((item) => item is Map<String, dynamic>).map((json) {
        try {
          return Domain.fromJson(json as Map<String, dynamic>);
        } catch (e) {
          print('Error parsing domain: $json');
          print('Error details: $e');
          rethrow;
        }
      }).toList();

      print('Successfully parsed ${domains.length} domains');
      return domains;
    } catch (e) {
      print('Error in getDomains: $e');
      throw ApiException('Failed to fetch domains: $e');
    }
  }

  /// Creates a new temporary email account
  Future<Account> createAccount(String address, String password) async {
    try {
      final body = {'address': address, 'password': password};

      final response = await _makeRequest(
        'POST',
        '/accounts',
        body: json.encode(body),
      );

      return Account.fromJson(
        json.decode(response.body) as Map<String, dynamic>,
      );
    } catch (e) {
      throw ApiException('Failed to create account: $e');
    }
  }

  /// Authenticates and returns a JWT token
  Future<String> authenticate(String address, String password) async {
    try {
      final body = {'address': address, 'password': password};

      try {
        final response = await _makeRequest(
          'POST',
          '/token',
          body: json.encode(body),
        );

        final data = json.decode(response.body) as Map<String, dynamic>;
        final token = data['token'] as String;

        // Store the token for future requests
        setAuthToken(token);

        return token;
      } catch (e) {
        // If authentication fails due to account not existing, clear the token
        if (e is ApiException && (e.statusCode == 401 || e.statusCode == 404)) {
          setAuthToken(null);
          throw ApiException(
              'Account not found or deleted. Please generate a new email.');
        }
        rethrow;
      }
    } catch (e) {
      throw ApiException('Failed to authenticate: $e');
    }
  }

  /// Gets account details
  Future<Account> getAccount(String accountId) async {
    try {
      final response = await _makeRequest('GET', '/accounts/$accountId');
      return Account.fromJson(
        json.decode(response.body) as Map<String, dynamic>,
      );
    } catch (e) {
      throw ApiException('Failed to fetch account: $e');
    }
  }

  /// Gets all messages for the authenticated account
  Future<List<Message>> getMessages({int page = 1}) async {
    try {
      final response = await _makeRequest('GET', '/messages?page=$page');

      // Log raw response for debugging
      print('Messages API Response Status: ${response.statusCode}');
      print('Messages API Response Body: ${response.body}');

      // Handle empty responses
      if (response.body.isEmpty) {
        print('Empty response body received');
        return [];
      }

      final data = json.decode(response.body);

      // Handle null response
      if (data == null) {
        print('Null response data received');
        return [];
      }

      List<dynamic> messagesList;

      if (data is List) {
        // Direct array response
        messagesList = data;
      } else if (data is Map<String, dynamic>) {
        if (data['hydra:member'] is List) {
          // Hydra collection response
          messagesList = data['hydra:member'] as List;
        } else if (data['messages'] is List) {
          // Alternative response format
          messagesList = data['messages'] as List;
        } else if (data.isEmpty) {
          print('Empty data object received');
          return [];
        } else {
          throw ApiException(
              'Invalid response format: expected a list or object with messages. '
              'Got: ${data.runtimeType} with keys: ${data.keys.join(', ')}');
        }
      } else {
        throw ApiException(
            'Invalid response format: expected JSON array or object. '
            'Got: ${data.runtimeType}');
      }

      // Convert and validate each message with enhanced error handling
      final List<Message> messages = [];
      for (final item in messagesList) {
        if (item is! Map<String, dynamic>) {
          print('Skipping invalid message format: $item');
          continue;
        }

        try {
          final sanitizedJson = {
            'id': item['id'] ?? '',
            'accountId': item['accountId'] ?? '',
            'msgid': item['msgid'] ?? '',
            'from': item['from'] ??
                {'address': 'unknown@example.com', 'name': 'Unknown'},
            'to': (item['to'] as List?)?.whereType<Map>().toList() ?? [],
            'cc': (item['cc'] as List?)?.whereType<Map>().toList() ?? [],
            'bcc': (item['bcc'] as List?)?.whereType<Map>().toList() ?? [],
            'subject': item['subject'] ?? 'No Subject',
            'seen': item['seen'] ?? false,
            'flagged': item['flagged'] ?? false,
            'isDeleted': item['isDeleted'] ?? false,
            'verifications': (item['verifications'] as List?)
                    ?.whereType<String>()
                    .toList() ??
                [],
            'retention': item['retention'] ?? false,
            'retentionDate':
                item['retentionDate'] ?? DateTime.now().toIso8601String(),
            'text': item['text'] ?? '',
            'html': item['html'] ?? '',
            'hasAttachments': item['hasAttachments'] ?? false,
            'attachments':
                (item['attachments'] as List?)?.whereType<Map>().toList() ?? [],
            'size': item['size'] ?? 0,
            'downloadUrl': item['downloadUrl'] ?? '',
            'createdAt': item['createdAt'] ?? DateTime.now().toIso8601String(),
            'updatedAt': item['updatedAt'] ?? DateTime.now().toIso8601String(),
          };

          messages.add(Message.fromJson(sanitizedJson));
          print('Successfully parsed message: ${sanitizedJson['subject']}');
        } catch (e) {
          print('Error parsing message: $item');
          print('Error details: $e');
          // Continue processing other messages instead of throwing
        }
      }

      print('Successfully parsed ${messages.length} messages');
      return messages;
    } catch (e) {
      print('Error in getMessages: $e');
      throw ApiException('Failed to fetch messages: $e');
    }
  }

  /// Gets a specific message by ID
  Future<Message> getMessage(String messageId) async {
    try {
      final response = await _makeRequest('GET', '/messages/$messageId');

      // Log response for debugging
      print('Message Detail Response Status: ${response.statusCode}');
      print('Message Detail Response Body: ${response.body}');

      final data = json.decode(response.body);

      if (data == null) {
        throw ApiException('Received null response from server');
      }

      if (data is! Map<String, dynamic>) {
        throw ApiException(
            'Invalid response format: expected JSON object but got ${data.runtimeType}');
      }

      // Sanitize the message data
      final sanitizedJson = {
        'id': data['id'] ?? '',
        'accountId': data['accountId'] ?? '',
        'msgid': data['msgid'] ?? '',
        'from': data['from'] ??
            {'address': 'unknown@example.com', 'name': 'Unknown'},
        'to': (data['to'] as List?)?.whereType<Map>().toList() ?? [],
        'cc': (data['cc'] as List?)?.whereType<Map>().toList() ?? [],
        'bcc': (data['bcc'] as List?)?.whereType<Map>().toList() ?? [],
        'subject': data['subject'] ?? 'No Subject',
        'seen': data['seen'] ?? false,
        'flagged': data['flagged'] ?? false,
        'isDeleted': data['isDeleted'] ?? false,
        'verifications':
            (data['verifications'] as List?)?.whereType<String>().toList() ??
                [],
        'retention': data['retention'] ?? false,
        'retentionDate':
            data['retentionDate'] ?? DateTime.now().toIso8601String(),
        'text': data['text'] ?? '',
        'html': data['html'] ?? '',
        'hasAttachments': data['hasAttachments'] ?? false,
        'attachments':
            (data['attachments'] as List?)?.whereType<Map>().toList() ?? [],
        'size': data['size'] ?? 0,
        'downloadUrl': data['downloadUrl'] ?? '',
        'createdAt': data['createdAt'] ?? DateTime.now().toIso8601String(),
        'updatedAt': data['updatedAt'] ?? DateTime.now().toIso8601String(),
      };

      return Message.fromJson(sanitizedJson);
    } catch (e) {
      print('Error fetching message: $e');
      throw ApiException('Failed to fetch message: $e');
    }
  }

  /// Marks a message as seen
  Future<Message> markMessageAsSeen(String messageId) async {
    try {
      final response = await _makeRequest(
        'PATCH',
        '/messages/$messageId',
        body: json.encode({'seen': true}),
      );
      return Message.fromJson(
        json.decode(response.body) as Map<String, dynamic>,
      );
    } catch (e) {
      throw ApiException('Failed to mark message as seen: $e');
    }
  }

  /// Deletes a message
  Future<void> deleteMessage(String messageId) async {
    try {
      await _makeRequest('DELETE', '/messages/$messageId');
    } catch (e) {
      throw ApiException('Failed to delete message: $e');
    }
  }

  /// Deletes the account
  Future<void> deleteAccount(String accountId) async {
    try {
      await _makeRequest('DELETE', '/accounts/$accountId');
      // Clear the auth token after successful deletion
      setAuthToken(null);
      print('Account successfully deleted and token cleared');
    } catch (e) {
      // If the account is already deleted, just clear the token
      if (e is ApiException && (e.statusCode == 401 || e.statusCode == 404)) {
        setAuthToken(null);
        print('Account already deleted, cleared token');
        return;
      }
      throw ApiException('Failed to delete account: $e');
    }
  }

  /// Makes an HTTP request with bounded exponential backoff for transient
  /// server failures and rate limits.
  Future<http.Response> _makeRequest(
    String method,
    String endpoint, {
    String? body,
  }) async {
    final uri = Uri.parse('$_baseUrl$endpoint');
    final headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (_authToken != null) 'Authorization': 'Bearer $_authToken',
    };

    for (var attempt = 0; ; attempt++) {
      try {
        final response = switch (method.toUpperCase()) {
          'GET' => await _httpClient
              .get(uri, headers: headers)
              .timeout(AppConfig.timeoutDuration),
          'POST' => await _httpClient
              .post(uri, headers: headers, body: body)
              .timeout(AppConfig.timeoutDuration),
          'PATCH' => await _httpClient
              .patch(uri, headers: headers, body: body)
              .timeout(AppConfig.timeoutDuration),
          'DELETE' => await _httpClient
              .delete(uri, headers: headers)
              .timeout(AppConfig.timeoutDuration),
          _ => throw ApiException('Unsupported HTTP method: $method'),
        };

        if (response.statusCode >= 200 && response.statusCode < 300) {
          return response;
        }

        final isTransient =
            response.statusCode == 429 || response.statusCode >= 500;
        if (isTransient && attempt < AppConfig.maxRetryAttempts) {
          await _waitBeforeRetry(attempt);
          continue;
        }

        var errorMessage = 'HTTP ${response.statusCode}';
        try {
          final decoded = json.decode(response.body);
          if (decoded is Map<String, dynamic>) {
            final detail = decoded['detail'] ?? decoded['message'];
            if (detail is String && detail.isNotEmpty) {
              errorMessage = detail;
            }
          }
        } catch (_) {
          // Keep the HTTP status when the server response is not JSON.
        }

        if (response.statusCode == 401) {
          setAuthToken(null);
          if (errorMessage.contains('no longer exists')) {
            errorMessage =
                'Account has been deleted. Please generate a new email.';
          }
        }

        throw ApiException(errorMessage, response.statusCode);
      } on SocketException {
        throw const ApiException('No internet connection');
      } on HttpException catch (e) {
        throw ApiException('Network error: $e');
      } catch (e) {
        if (e is ApiException) rethrow;
        throw ApiException('Unexpected error: $e');
      }
    }
  }

  Future<void> _waitBeforeRetry(int attempt) async {
    final backoffDuration = Duration(
      milliseconds: (AppConfig.initialBackoff.inMilliseconds *
              pow(AppConfig.backoffMultiplier, attempt))
          .round(),
    );
    final clampedDuration =
        backoffDuration.inMilliseconds > AppConfig.maxBackoff.inMilliseconds
            ? AppConfig.maxBackoff
            : backoffDuration;
    await Future.delayed(clampedDuration);
  }

  /// Generates a random email address using available domains
  Future<String> generateRandomEmail() async {
    final domains = await getDomains();
    if (domains.isEmpty) {
      throw const ApiException('No domains available');
    }

    // Filter for active, non-private domains
    final activeDomains =
        domains.where((d) => d.isActive && !d.isPrivate).toList();
    if (activeDomains.isEmpty) {
      throw const ApiException('No active domains available');
    }

    final random = Random();
    final domain = activeDomains[random.nextInt(activeDomains.length)];

    // Generate random username (8-12 characters)
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final length = 8 + random.nextInt(5);
    final username = List.generate(
      length,
      (index) => chars[random.nextInt(chars.length)],
    ).join();

    return '$username@${domain.domain}';
  }

  /// Generates a random password
  String generateRandomPassword() {
    const chars =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!@#\$%^&*';
    final random = Random();
    return List.generate(
      16,
      (index) => chars[random.nextInt(chars.length)],
    ).join();
  }

  /// Disposes of the HTTP client
  void dispose() {
    _httpClient.close();
  }
}
