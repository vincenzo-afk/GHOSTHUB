import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:mockito/annotations.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

import 'package:ghosthub/services/api_client.dart';

import './api_client_test.mocks.dart';

@GenerateMocks([http.Client])
void main() {
  group('ApiClient', () {
    late ApiClient apiClient;
    late MockClient mockHttpClient;

    setUp(() {
      mockHttpClient = MockClient();
      apiClient = ApiClient(httpClient: mockHttpClient);
    });

    tearDown(() {
      apiClient.dispose();
    });

    group('getDomains', () {
      test('should return list of domains on successful response', () async {
        // Arrange
        final responseBody = {
          'hydra:member': [
            {
              'id': '1',
              'domain': 'example.com',
              'isActive': true,
              'isPrivate': false,
              'createdAt': '2023-01-01T00:00:00Z',
              'updatedAt': '2023-01-01T00:00:00Z',
            },
          ],
        };

        when(mockHttpClient.get(any, headers: anyNamed('headers'))).thenAnswer(
          (_) async => http.Response(
            json.encode(responseBody),
            200,
            headers: {'content-type': 'application/json'},
          ),
        );

        // Act
        final domains = await apiClient.getDomains();

        // Assert
        expect(domains, hasLength(1));
        expect(domains.first.domain, equals('example.com'));
        expect(domains.first.isActive, isTrue);
      });

      test('should throw ApiException on HTTP error', () async {
        // Arrange
        when(mockHttpClient.get(any, headers: anyNamed('headers'))).thenAnswer(
          (_) async => http.Response(
            '{"message": "Not found"}',
            404,
            headers: {'content-type': 'application/json'},
          ),
        );

        // Act & Assert
        expect(() => apiClient.getDomains(), throwsA(isA<ApiException>()));
      });

      test('should return empty list when hydra:member is null', () async {
        // Arrange
        final responseBody = {'hydra:member': null};

        when(mockHttpClient.get(any, headers: anyNamed('headers'))).thenAnswer(
          (_) async => http.Response(
            json.encode(responseBody),
            200,
            headers: {'content-type': 'application/json'},
          ),
        );

        // Act
        final domains = await apiClient.getDomains();

        // Assert
        expect(domains, isEmpty);
      });
    });

    group('createAccount', () {
      test('should return account on successful creation', () async {
        // Arrange
        final responseBody = {
          'id': '123',
          'address': 'test@example.com',
          'quota': 100,
          'used': 0,
          'isDisabled': false,
          'isDeleted': false,
          'createdAt': '2023-01-01T00:00:00Z',
          'updatedAt': '2023-01-01T00:00:00Z',
        };

        when(
          mockHttpClient.post(
            any,
            headers: anyNamed('headers'),
            body: anyNamed('body'),
          ),
        ).thenAnswer(
          (_) async => http.Response(
            json.encode(responseBody),
            201,
            headers: {'content-type': 'application/json'},
          ),
        );

        // Act
        final account = await apiClient.createAccount(
          'test@example.com',
          'password',
        );

        // Assert
        expect(account.id, equals('123'));
        expect(account.address, equals('test@example.com'));
        expect(account.quota, equals(100));
      });

      test('should send correct request body', () async {
        // Arrange
        final responseBody = {
          'id': '123',
          'address': 'test@example.com',
          'quota': 100,
          'used': 0,
          'isDisabled': false,
          'isDeleted': false,
          'createdAt': '2023-01-01T00:00:00Z',
          'updatedAt': '2023-01-01T00:00:00Z',
        };

        when(
          mockHttpClient.post(
            any,
            headers: anyNamed('headers'),
            body: anyNamed('body'),
          ),
        ).thenAnswer(
          (_) async => http.Response(
            json.encode(responseBody),
            201,
            headers: {'content-type': 'application/json'},
          ),
        );

        // Act
        await apiClient.createAccount('test@example.com', 'password123');

        // Assert
        final capturedCall = verify(
          mockHttpClient.post(
            any,
            headers: anyNamed('headers'),
            body: captureAnyNamed('body'),
          ),
        ).captured;

        final requestBody = json.decode(capturedCall.first as String);
        expect(requestBody['address'], equals('test@example.com'));
        expect(requestBody['password'], equals('password123'));
      });
    });

    group('authenticate', () {
      test(
        'should return token and set auth token on successful authentication',
        () async {
          // Arrange
          const token = 'jwt-token-123';
          final responseBody = {'token': token};

          when(
            mockHttpClient.post(
              any,
              headers: anyNamed('headers'),
              body: anyNamed('body'),
            ),
          ).thenAnswer(
            (_) async => http.Response(
              json.encode(responseBody),
              200,
              headers: {'content-type': 'application/json'},
            ),
          );

          // Act
          final result = await apiClient.authenticate(
            'test@example.com',
            'password',
          );

          // Assert
          expect(result, equals(token));
          expect(apiClient.authToken, equals(token));
        },
      );

      test('should throw ApiException on authentication failure', () async {
        // Arrange
        when(
          mockHttpClient.post(
            any,
            headers: anyNamed('headers'),
            body: anyNamed('body'),
          ),
        ).thenAnswer(
          (_) async => http.Response(
            '{"message": "Invalid credentials"}',
            401,
            headers: {'content-type': 'application/json'},
          ),
        );

        // Act & Assert
        expect(
          () => apiClient.authenticate('test@example.com', 'wrongpassword'),
          throwsA(isA<ApiException>()),
        );
      });
    });

    group('getMessages', () {
      test('should return list of messages when authenticated', () async {
        // Arrange
        apiClient.setAuthToken('jwt-token-123');

        final responseBody = {
          'hydra:member': [
            {
              'id': 'msg-1',
              'accountId': 'acc-1',
              'msgid': '<msg@example.com>',
              'from': {'address': 'sender@example.com', 'name': 'Sender'},
              'to': [
                {'address': 'test@example.com'},
              ],
              'cc': [],
              'bcc': [],
              'subject': 'Test Subject',
              'seen': false,
              'flagged': false,
              'isDeleted': false,
              'verifications': [],
              'retention': true,
              'retentionDate': '2023-12-31T23:59:59Z',
              'text': 'Test message content',
              'html': '<p>Test message content</p>',
              'hasAttachments': false,
              'attachments': [],
              'size': 1024,
              'downloadUrl': 'https://api.mail.tm/messages/msg-1/download',
              'createdAt': '2023-01-01T00:00:00Z',
              'updatedAt': '2023-01-01T00:00:00Z',
            },
          ],
        };

        when(mockHttpClient.get(any, headers: anyNamed('headers'))).thenAnswer(
          (_) async => http.Response(
            json.encode(responseBody),
            200,
            headers: {'content-type': 'application/json'},
          ),
        );

        // Act
        final messages = await apiClient.getMessages();

        // Assert
        expect(messages, hasLength(1));
        expect(messages.first.id, equals('msg-1'));
        expect(messages.first.subject, equals('Test Subject'));
        expect(messages.first.seen, isFalse);

        // Verify authorization header was sent
        verify(
          mockHttpClient.get(
            any,
            headers: argThat(contains('Authorization'), named: 'headers'),
          ),
        ).called(1);
      });

      test('should return empty list when no messages', () async {
        // Arrange
        apiClient.setAuthToken('jwt-token-123');

        final responseBody = {'hydra:member': []};

        when(mockHttpClient.get(any, headers: anyNamed('headers'))).thenAnswer(
          (_) async => http.Response(
            json.encode(responseBody),
            200,
            headers: {'content-type': 'application/json'},
          ),
        );

        // Act
        final messages = await apiClient.getMessages();

        // Assert
        expect(messages, isEmpty);
      });
    });

    group('generateRandomEmail', () {
      test('should generate email with available domain', () async {
        // Arrange
        final responseBody = {
          'hydra:member': [
            {
              'id': '1',
              'domain': 'example.com',
              'isActive': true,
              'isPrivate': false,
              'createdAt': '2023-01-01T00:00:00Z',
              'updatedAt': '2023-01-01T00:00:00Z',
            },
          ],
        };

        when(mockHttpClient.get(any, headers: anyNamed('headers'))).thenAnswer(
          (_) async => http.Response(
            json.encode(responseBody),
            200,
            headers: {'content-type': 'application/json'},
          ),
        );

        // Act
        final email = await apiClient.generateRandomEmail();

        // Assert
        expect(email, contains('@example.com'));
        expect(email.split('@').first.length, greaterThanOrEqualTo(8));
        expect(email.split('@').first.length, lessThanOrEqualTo(12));
      });

      test('should throw exception when no domains available', () async {
        // Arrange
        final responseBody = {'hydra:member': []};

        when(mockHttpClient.get(any, headers: anyNamed('headers'))).thenAnswer(
          (_) async => http.Response(
            json.encode(responseBody),
            200,
            headers: {'content-type': 'application/json'},
          ),
        );

        // Act & Assert
        expect(
          () => apiClient.generateRandomEmail(),
          throwsA(isA<ApiException>()),
        );
      });
    });

    group('generateRandomPassword', () {
      test('should generate 16 character password', () {
        // Act
        final password = apiClient.generateRandomPassword();

        // Assert
        expect(password.length, equals(16));
        expect(password, matches(RegExp(r'^[a-zA-Z0-9!@#$%^&*]+$')));
      });

      test('should generate different passwords', () {
        // Act
        final password1 = apiClient.generateRandomPassword();
        final password2 = apiClient.generateRandomPassword();

        // Assert
        expect(password1, isNot(equals(password2)));
      });
    });
  });
}
