import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mockito/mockito.dart';
import 'package:mockito/annotations.dart';

import 'package:ghosthub/providers/messages_provider.dart';
import 'package:ghosthub/providers/account_provider.dart';
import 'package:ghosthub/services/api_client.dart';
import 'package:ghosthub/models/message.dart';
import 'package:ghosthub/models/account.dart';

import './messages_provider_test.mocks.dart';

@GenerateMocks([ApiClient])
void main() {
  group('MessagesProvider', () {
    late MockApiClient mockApiClient;
    late ProviderContainer container;

    setUp(() {
      mockApiClient = MockApiClient();

      container = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(mockApiClient)],
      );
    });

    tearDown(() {
      container.dispose();
    });

    test('initial state should be empty', () {
      // Act
      final state = container.read(messagesProvider);

      // Assert
      expect(state.messages, isEmpty);
      expect(state.isLoading, isFalse);
      expect(state.isRefreshing, isFalse);
      expect(state.error, isNull);
      expect(state.lastUpdated, isNull);
    });

    test('loadMessages should update state with messages on success', () async {
      // Arrange
      final mockAccount = Account(
        id: 'acc-1',
        address: 'test@example.com',
        quota: 100,
        used: 0,
        isDisabled: false,
        isDeleted: false,
        createdAt: DateTime.parse('2023-01-01T00:00:00Z'),
        updatedAt: DateTime.parse('2023-01-01T00:00:00Z'),
      );

      final mockMessages = [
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
          subject: 'Test Subject',
          seen: false,
          flagged: false,
          isDeleted: false,
          verifications: const [],
          retention: true,
          retentionDate: DateTime.parse('2023-12-31T23:59:59Z'),
          text: 'Test message content',
          html: '<p>Test message content</p>',
          hasAttachments: false,
          attachments: const [],
          size: 1024,
          downloadUrl: 'https://api.mail.tm/messages/msg-1/download',
          createdAt: DateTime.parse('2023-01-01T00:00:00Z'),
          updatedAt: DateTime.parse('2023-01-01T00:00:00Z'),
        ),
      ];

      // Set up account state
      container.read(accountProvider.notifier).state = AccountState(
        account: mockAccount,
      );

      when(mockApiClient.getMessages()).thenAnswer((_) async => mockMessages);

      // Act
      await container.read(messagesProvider.notifier).loadMessages();

      // Assert
      final state = container.read(messagesProvider);
      expect(state.messages, hasLength(1));
      expect(state.messages.first.id, equals('msg-1'));
      expect(state.isLoading, isFalse);
      expect(state.error, isNull);
      expect(state.lastUpdated, isNotNull);
    });

    test('loadMessages should set error state on API failure', () async {
      // Arrange
      final mockAccount = Account(
        id: 'acc-1',
        address: 'test@example.com',
        quota: 100,
        used: 0,
        isDisabled: false,
        isDeleted: false,
        createdAt: DateTime.parse('2023-01-01T00:00:00Z'),
        updatedAt: DateTime.parse('2023-01-01T00:00:00Z'),
      );

      container.read(accountProvider.notifier).state = AccountState(
        account: mockAccount,
      );

      when(mockApiClient.getMessages()).thenThrow(Exception('API Error'));

      // Act
      await container.read(messagesProvider.notifier).loadMessages();

      // Assert
      final state = container.read(messagesProvider);
      expect(state.messages, isEmpty);
      expect(state.isLoading, isFalse);
      expect(state.error, contains('API Error'));
    });

    test(
      'loadMessages should not proceed when no account is available',
      () async {
        // Arrange
        container.read(accountProvider.notifier).state = const AccountState(
          isLoading: false,
        );

        // Act
        await container.read(messagesProvider.notifier).loadMessages();

        // Assert
        final state = container.read(messagesProvider);
        expect(state.error, equals('No active account found'));
        verifyNever(mockApiClient.getMessages());
      },
    );

    test('refresh should call loadMessages with isRefresh=true', () async {
      // Arrange
      final mockAccount = Account(
        id: 'acc-1',
        address: 'test@example.com',
        quota: 100,
        used: 0,
        isDisabled: false,
        isDeleted: false,
        createdAt: DateTime.parse('2023-01-01T00:00:00Z'),
        updatedAt: DateTime.parse('2023-01-01T00:00:00Z'),
      );

      container.read(accountProvider.notifier).state = AccountState(
        account: mockAccount,
      );

      when(mockApiClient.getMessages()).thenAnswer((_) async => []);

      // Act
      await container.read(messagesProvider.notifier).refresh();

      // Assert
      verify(mockApiClient.getMessages()).called(1);
    });

    test('getMessage should fetch details when message is not cached', () async {
      final detail = Message(
        id: 'msg-2',
        accountId: 'acc-1',
        msgid: '<msg-2@example.com>',
        from: const MessageAddress(address: 'sender@example.com'),
        to: const [MessageAddress(address: 'test@example.com')],
        cc: const [],
        bcc: const [],
        subject: 'Full message',
        seen: false,
        flagged: false,
        isDeleted: false,
        verifications: const [],
        retention: true,
        retentionDate: DateTime.parse('2023-12-31T23:59:59Z'),
        text: 'Complete message body',
        html: '<p>Complete message body</p>',
        hasAttachments: false,
        attachments: const [],
        size: 512,
        downloadUrl: 'https://api.mail.tm/messages/msg-2/download',
        createdAt: DateTime.parse('2023-01-01T00:00:00Z'),
        updatedAt: DateTime.parse('2023-01-01T00:00:00Z'),
      );
      when(mockApiClient.getMessage('msg-2'))
          .thenAnswer((_) async => detail);

      final result = await container
          .read(messagesProvider.notifier)
          .getMessage('msg-2');

      expect(result, same(detail));
      verify(mockApiClient.getMessage('msg-2')).called(1);
    });

    test('markMessageAsSeen should update message in state', () async {
      // Arrange
      final initialMessage = Message(
        id: 'msg-1',
        accountId: 'acc-1',
        msgid: '<msg@example.com>',
        from: const MessageAddress(address: 'sender@example.com'),
        to: const [MessageAddress(address: 'test@example.com')],
        cc: const [],
        bcc: const [],
        subject: 'Test Subject',
        seen: false,
        flagged: false,
        isDeleted: false,
        verifications: const [],
        retention: true,
        retentionDate: DateTime.parse('2023-12-31T23:59:59Z'),
        text: 'Test message content',
        html: '<p>Test message content</p>',
        hasAttachments: false,
        attachments: const [],
        size: 1024,
        downloadUrl: 'https://api.mail.tm/messages/msg-1/download',
        createdAt: DateTime.parse('2023-01-01T00:00:00Z'),
        updatedAt: DateTime.parse('2023-01-01T00:00:00Z'),
      );

      final updatedMessage = Message(
        id: 'msg-1',
        accountId: 'acc-1',
        msgid: '<msg@example.com>',
        from: const MessageAddress(address: 'sender@example.com'),
        to: const [MessageAddress(address: 'test@example.com')],
        cc: const [],
        bcc: const [],
        subject: 'Test Subject',
        seen: true, // Changed to seen
        flagged: false,
        isDeleted: false,
        verifications: const [],
        retention: true,
        retentionDate: DateTime.parse('2023-12-31T23:59:59Z'),
        text: 'Test message content',
        html: '<p>Test message content</p>',
        hasAttachments: false,
        attachments: const [],
        size: 1024,
        downloadUrl: 'https://api.mail.tm/messages/msg-1/download',
        createdAt: DateTime.parse('2023-01-01T00:00:00Z'),
        updatedAt: DateTime.parse('2023-01-01T00:00:00Z'),
      );

      // Set initial state
      container.read(messagesProvider.notifier).state = MessagesState(
        messages: [initialMessage],
      );

      when(
        mockApiClient.markMessageAsSeen('msg-1'),
      ).thenAnswer((_) async => updatedMessage);

      // Act
      await container
          .read(messagesProvider.notifier)
          .markMessageAsSeen('msg-1');

      // Assert
      final state = container.read(messagesProvider);
      expect(state.messages.first.seen, isTrue);
      verify(mockApiClient.markMessageAsSeen('msg-1')).called(1);
    });

    test('deleteMessage should remove message from state', () async {
      // Arrange
      final message = Message(
        id: 'msg-1',
        accountId: 'acc-1',
        msgid: '<msg@example.com>',
        from: const MessageAddress(address: 'sender@example.com'),
        to: const [MessageAddress(address: 'test@example.com')],
        cc: const [],
        bcc: const [],
        subject: 'Test Subject',
        seen: false,
        flagged: false,
        isDeleted: false,
        verifications: const [],
        retention: true,
        retentionDate: DateTime.parse('2023-12-31T23:59:59Z'),
        text: 'Test message content',
        html: '<p>Test message content</p>',
        hasAttachments: false,
        attachments: const [],
        size: 1024,
        downloadUrl: 'https://api.mail.tm/messages/msg-1/download',
        createdAt: DateTime.parse('2023-01-01T00:00:00Z'),
        updatedAt: DateTime.parse('2023-01-01T00:00:00Z'),
      );

      // Set initial state
      container.read(messagesProvider.notifier).state = MessagesState(
        messages: [message],
      );

      when(mockApiClient.deleteMessage('msg-1')).thenAnswer((_) async {});

      // Act
      await container.read(messagesProvider.notifier).deleteMessage('msg-1');

      // Assert
      final state = container.read(messagesProvider);
      expect(state.messages, isEmpty);
      verify(mockApiClient.deleteMessage('msg-1')).called(1);
    });

    test('clearError should remove error from state', () {
      // Arrange
      container.read(messagesProvider.notifier).state = const MessagesState(
        isLoading: false,
        error: 'Some error',
      );

      // Act
      container.read(messagesProvider.notifier).clearError();

      // Assert
      final state = container.read(messagesProvider);
      expect(state.error, isNull);
    });
  });

  group('unreadCountProvider', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer();
    });

    tearDown(() {
      container.dispose();
    });

    test('should return correct unread count', () {
      // Arrange
      final seenMessage = Message(
        id: 'msg-1',
        accountId: 'acc-1',
        msgid: '<msg1@example.com>',
        from: const MessageAddress(address: 'sender@example.com'),
        to: const [MessageAddress(address: 'test@example.com')],
        cc: const [],
        bcc: const [],
        subject: 'Seen Message',
        seen: true,
        flagged: false,
        isDeleted: false,
        verifications: const [],
        retention: true,
        retentionDate: DateTime.parse('2023-12-31T23:59:59Z'),
        text: 'Content',
        html: '<p>Content</p>',
        hasAttachments: false,
        attachments: const [],
        size: 1024,
        downloadUrl: 'https://api.mail.tm/messages/msg-1/download',
        createdAt: DateTime.parse('2023-01-01T00:00:00Z'),
        updatedAt: DateTime.parse('2023-01-01T00:00:00Z'),
      );

      final unseenMessage = Message(
        id: 'msg-2',
        accountId: 'acc-1',
        msgid: '<msg2@example.com>',
        from: const MessageAddress(address: 'sender@example.com'),
        to: const [MessageAddress(address: 'test@example.com')],
        cc: const [],
        bcc: const [],
        subject: 'Unseen Message',
        seen: false,
        flagged: false,
        isDeleted: false,
        verifications: const [],
        retention: true,
        retentionDate: DateTime.parse('2023-12-31T23:59:59Z'),
        text: 'Content',
        html: '<p>Content</p>',
        hasAttachments: false,
        attachments: const [],
        size: 1024,
        downloadUrl: 'https://api.mail.tm/messages/msg-2/download',
        createdAt: DateTime.parse('2023-01-01T00:00:00Z'),
        updatedAt: DateTime.parse('2023-01-01T00:00:00Z'),
      );

      container.read(messagesProvider.notifier).state = MessagesState(
        messages: [seenMessage, unseenMessage],
      );

      // Act
      final unreadCount = container.read(unreadCountProvider);

      // Assert
      expect(unreadCount, equals(1));
    });

    test('should return 0 when all messages are seen', () {
      // Arrange
      final seenMessage = Message(
        id: 'msg-1',
        accountId: 'acc-1',
        msgid: '<msg@example.com>',
        from: const MessageAddress(address: 'sender@example.com'),
        to: const [MessageAddress(address: 'test@example.com')],
        cc: const [],
        bcc: const [],
        subject: 'Seen Message',
        seen: true,
        flagged: false,
        isDeleted: false,
        verifications: const [],
        retention: true,
        retentionDate: DateTime.parse('2023-12-31T23:59:59Z'),
        text: 'Content',
        html: '<p>Content</p>',
        hasAttachments: false,
        attachments: const [],
        size: 1024,
        downloadUrl: 'https://api.mail.tm/messages/msg-1/download',
        createdAt: DateTime.parse('2023-01-01T00:00:00Z'),
        updatedAt: DateTime.parse('2023-01-01T00:00:00Z'),
      );

      container.read(messagesProvider.notifier).state = MessagesState(
        messages: [seenMessage],
      );

      // Act
      final unreadCount = container.read(unreadCountProvider);

      // Assert
      expect(unreadCount, equals(0));
    });
  });
}
