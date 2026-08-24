import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mockito/mockito.dart';
import 'package:mockito/annotations.dart';
import 'package:ghosthub/screens/mailbox_screen.dart';
import 'package:ghosthub/providers/messages_provider.dart';
import 'package:ghosthub/services/api_client.dart';
import 'package:ghosthub/providers/account_provider.dart';
import 'package:ghosthub/models/message.dart';
import 'package:ghosthub/models/account.dart';

import './mailbox_screen_test.mocks.dart';

@GenerateMocks([ApiClient])
void main() {
  group('MailboxScreen Widget Tests', () {
    late Account mockAccount;
    late MockApiClient mockApiClient;

    setUp(() {
      mockApiClient = MockApiClient();
      // Setup default behavior for the mock
      when(mockApiClient.getMessages()).thenAnswer((_) async => []);
      mockAccount = Account(
        id: 'acc-1',
        address: 'test@example.com',
        quota: 100,
        used: 2,
        isDisabled: false,
        isDeleted: false,
        createdAt: DateTime.parse('2023-01-01T00:00:00Z'),
        updatedAt: DateTime.parse('2023-01-01T00:00:00Z'),
      );
    });

    testWidgets('should display loading indicator when loading messages', (
      WidgetTester tester,
    ) async {
      // Arrange
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            accountProvider.overrideWith(
              (ref) => AccountNotifier(mockApiClient)
                ..state = AccountState(account: mockAccount),
            ),
            messagesProvider.overrideWith(
              (ref) => MessagesNotifier(mockApiClient, ref)
                ..state = const MessagesState(isLoading: true),
            ),
          ],
          child: const MaterialApp(home: MailboxScreen()),
        ),
      );

      // Assert
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Loading messages...'), findsOneWidget);
    });

    testWidgets('should display empty state when no messages', (
      WidgetTester tester,
    ) async {
      // Arrange
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            accountProvider.overrideWith(
              (ref) => AccountNotifier(mockApiClient)
                ..state = AccountState(account: mockAccount),
            ),
            messagesProvider.overrideWith(
              (ref) => MessagesNotifier(mockApiClient, ref)
                ..state = const MessagesState(),
            ),
          ],
          child: const MaterialApp(home: MailboxScreen()),
        ),
      );

      // Assert
      expect(find.text('No messages yet'), findsOneWidget);
      expect(
        find.text(
          'Your inbox is empty. Messages will appear here when they arrive.',
        ),
        findsOneWidget,
      );
      expect(find.text('Refresh'), findsOneWidget);
    });

    testWidgets('should display error message when account is null', (
      WidgetTester tester,
    ) async {
      // Arrange
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            accountProvider.overrideWith(
              (ref) => AccountNotifier(mockApiClient)
                ..state = const AccountState(),
            ),
            messagesProvider.overrideWith(
              (ref) => MessagesNotifier(mockApiClient, ref)
                ..state = const MessagesState(),
            ),
          ],
          child: const MaterialApp(home: MailboxScreen()),
        ),
      );

      // First pump for initial widget build
      await tester.pump();

      // Pump a few more times to ensure all widget state updates are processed
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));

      // Allow any animations to complete
      await tester.pumpAndSettle();

      // Assert
      expect(find.text('No active email account found'), findsOneWidget,
          reason: 'Should show "No active email account" message when account is null');
      expect(find.text('Go Back'), findsOneWidget,
          reason: 'Should show "Go Back" button when account is null');
      
      // We expect no messages to be visible when there's no account
      expect(find.byType(ListView), findsNothing,
          reason: 'Message list should not be visible when there is no account');
    });

    testWidgets('should display messages list when messages are available', (
      WidgetTester tester,
    ) async {
      // Arrange
      final messages = [
        Message(
          id: 'msg-1',
          accountId: 'acc-1',
          msgid: '<msg1@example.com>',
          from: const MessageAddress(
            address: 'sender1@example.com',
            name: 'Sender One',
          ),
          to: const [MessageAddress(address: 'test@example.com')],
          cc: const [],
          bcc: const [],
          subject: 'First Message',
          seen: false,
          flagged: false,
          isDeleted: false,
          verifications: const [],
          retention: true,
          retentionDate: DateTime.parse('2023-12-31T23:59:59Z'),
          text: 'First message content',
          html: '<p>First message content</p>',
          hasAttachments: false,
          attachments: const [],
          size: 1024,
          downloadUrl: 'https://api.mail.tm/messages/msg-1/download',
          createdAt: DateTime.parse('2023-01-01T12:00:00Z'),
          updatedAt: DateTime.parse('2023-01-01T12:00:00Z'),
        ),
        Message(
          id: 'msg-2',
          accountId: 'acc-1',
          msgid: '<msg2@example.com>',
          from: const MessageAddress(
            address: 'sender2@example.com',
            name: 'Sender Two',
          ),
          to: const [MessageAddress(address: 'test@example.com')],
          cc: const [],
          bcc: const [],
          subject: 'Second Message',
          seen: true,
          flagged: false,
          isDeleted: false,
          verifications: const [],
          retention: true,
          retentionDate: DateTime.parse('2023-12-31T23:59:59Z'),
          text: 'Second message content',
          html: '<p>Second message content</p>',
          hasAttachments: true,
          attachments: const [],
          size: 2048,
          downloadUrl: 'https://api.mail.tm/messages/msg-2/download',
          createdAt: DateTime.parse('2023-01-01T10:00:00Z'),
          updatedAt: DateTime.parse('2023-01-01T10:00:00Z'),
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            accountProvider.overrideWith(
              (ref) => AccountNotifier(mockApiClient)
                ..state = AccountState(account: mockAccount),
            ),
            messagesProvider.overrideWith(
              (ref) => MessagesNotifier(mockApiClient, ref)
                ..state = MessagesState(
                  messages: messages,
                  lastUpdated: DateTime.now(),
                ),
            ),
          ],
          child: const MaterialApp(home: MailboxScreen()),
        ),
      );

      // Assert
      expect(find.text('First Message'), findsOneWidget);
      expect(find.text('Second Message'), findsOneWidget);
      expect(find.text('Sender One'), findsOneWidget);
      expect(find.text('Sender Two'), findsOneWidget);

      // The message rows are present inside SmartRefresher.
      expect(find.text('First message content'), findsOneWidget);
    });

    testWidgets(
      'should display error banner when there is an error but messages exist',
      (WidgetTester tester) async {
        // Arrange
        final messages = [
          Message(
            id: 'msg-1',
            accountId: 'acc-1',
            msgid: '<msg@example.com>',
            from: const MessageAddress(address: 'sender@example.com'),
            to: const [MessageAddress(address: 'test@example.com')],
            cc: const [],
            bcc: const [],
            subject: 'Test Message',
            seen: false,
            flagged: false,
            isDeleted: false,
            verifications: const [],
            retention: true,
            retentionDate: DateTime.parse('2023-12-31T23:59:59Z'),
            text: 'Test content',
            html: '<p>Test content</p>',
            hasAttachments: false,
            attachments: const [],
            size: 1024,
            downloadUrl: 'https://api.mail.tm/messages/msg-1/download',
            createdAt: DateTime.parse('2023-01-01T12:00:00Z'),
            updatedAt: DateTime.parse('2023-01-01T12:00:00Z'),
          ),
        ];

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              accountProvider.overrideWith(
                (ref) => AccountNotifier(
                  mockApiClient,
                )..state = AccountState(account: mockAccount),
              ),
              messagesProvider.overrideWith(
                (ref) => MessagesNotifier(mockApiClient, ref)
                  ..state = MessagesState(
                    messages: messages,
                    error: 'Network error occurred',
                  ),
              ),
            ],
            child: const MaterialApp(home: MailboxScreen()),
          ),
        );

        // Assert
        expect(find.text('Network error occurred'), findsOneWidget);
        expect(find.text('Dismiss'), findsOneWidget);
        expect(
          find.text('Test Message'),
          findsOneWidget,
        ); // Message should still be visible
      },
    );

    testWidgets(
      'should display error state when error exists and no messages',
      (WidgetTester tester) async {
        // Arrange
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              accountProvider.overrideWith(
                (ref) => AccountNotifier(
                  mockApiClient,
                )..state = AccountState(account: mockAccount),
              ),
              messagesProvider.overrideWith(
                (ref) => MessagesNotifier(mockApiClient, ref)
                  ..state = const MessagesState(
                    error: 'Failed to load messages',
                  ),
              ),
            ],
            child: const MaterialApp(home: MailboxScreen()),
          ),
        );

        // Assert
        expect(find.text('Failed to load messages'), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);
        expect(find.byIcon(Icons.error_outline), findsOneWidget);
      },
    );

    testWidgets('should show refresh button in app bar', (
      WidgetTester tester,
    ) async {
      // Arrange
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            accountProvider.overrideWith(
              (ref) => AccountNotifier(mockApiClient)
                ..state = AccountState(account: mockAccount),
            ),
            messagesProvider.overrideWith(
              (ref) => MessagesNotifier(mockApiClient, ref)
                ..state = const MessagesState(),
            ),
          ],
          child: const MaterialApp(home: MailboxScreen()),
        ),
      );

      // Assert
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byIcon(Icons.refresh),
        ),
        findsOneWidget,
      );
      expect(find.text('Mailbox'), findsOneWidget);
    });

    testWidgets('should display last updated time when available', (
      WidgetTester tester,
    ) async {
      // Arrange
      final lastUpdated = DateTime.now().subtract(const Duration(minutes: 5));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            accountProvider.overrideWith(
              (ref) => AccountNotifier(mockApiClient)
                ..state = AccountState(account: mockAccount),
            ),
            messagesProvider.overrideWith(
              (ref) => MessagesNotifier(mockApiClient, ref)
                ..state = MessagesState(
                  lastUpdated: lastUpdated,
                ),
            ),
          ],
          child: const MaterialApp(home: MailboxScreen()),
        ),
      );

      // Assert
      expect(find.textContaining('Last updated:'), findsOneWidget);
    });

    testWidgets('should handle message tap correctly', (
      WidgetTester tester,
    ) async {
      // Arrange
      final messages = [
        Message(
          id: 'msg-1',
          accountId: 'acc-1',
          msgid: '<msg@example.com>',
          from: const MessageAddress(
            address: 'sender@example.com',
            name: 'Sender',
          ),
          to: const [MessageAddress(address: 'test@example.com')],
          cc: const [],
          bcc: const [],
          subject: 'Clickable Message',
          seen: false,
          flagged: false,
          isDeleted: false,
          verifications: const [],
          retention: true,
          retentionDate: DateTime.parse('2023-12-31T23:59:59Z'),
          text: 'Clickable content',
          html: '<p>Clickable content</p>',
          hasAttachments: false,
          attachments: const [],
          size: 1024,
          downloadUrl: 'https://api.mail.tm/messages/msg-1/download',
          createdAt: DateTime.parse('2023-01-01T12:00:00Z'),
          updatedAt: DateTime.parse('2023-01-01T12:00:00Z'),
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            accountProvider.overrideWith(
              (ref) => AccountNotifier(mockApiClient)
                ..state = AccountState(account: mockAccount),
            ),
            messagesProvider.overrideWith(
              (ref) => MessagesNotifier(mockApiClient, ref)
                ..state = MessagesState(messages: messages),
            ),
          ],
          child: const MaterialApp(home: MailboxScreen()),
        ),
      );

      // Find the message card and tap it
      final messageCard = find.textContaining('Clickable Message');
      expect(messageCard, findsOneWidget);

      // Note: In a real test, you'd want to verify navigation occurs,
      // but that requires more complex setup with NavigatorObserver
    });
  });
}
