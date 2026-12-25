import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mockito/mockito.dart';
import 'package:mockito/annotations.dart';

import 'package:ghosthub/providers/messages_provider.dart';
import 'package:ghosthub/providers/account_provider.dart';
import 'package:ghosthub/providers/blocked_senders_provider.dart';
import 'package:ghosthub/services/api_client.dart';
import 'package:ghosthub/models/message.dart';
import 'package:ghosthub/models/account.dart';

import './messages_provider_test.mocks.dart';

@GenerateMocks([ApiClient])
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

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

      when(mockApiClient.getMessages()).thenThrow(const ApiException('API Error'));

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
        container.read(accountProvider.notifier).state = const AccountState();

        // Act
        await container.read(messagesProvider.notifier).loadMessages();

        // Assert
        final state = container.read(messagesProvider);
        expect(state.error, equals('No active inbox'));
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

      // Set initial state
      container.read(messagesProvider.notifier).state = MessagesState(
        messages: [initialMessage],
      );

      when(
        mockApiClient.markMessageAsSeen('msg-1'),
      ).thenAnswer((_) async {});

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

    Account account(String id) => Account.fromJson({
          'id': id,
          'address': '$id@example.com',
        });
    Message message(String id, {bool seen = false}) =>
        Message.fromJson({'id': id, 'seen': seen});

    test('a failed delete puts the message back', () async {
      final notifier = container.read(messagesProvider.notifier);
      notifier.state = MessagesState(messages: [message('msg-1')]);
      when(mockApiClient.deleteMessage('msg-1'))
          .thenThrow(const ApiException('Offline'));

      expect(await notifier.deleteMessage('msg-1'), isFalse);
      expect(container.read(messagesProvider).messages, hasLength(1));
    });

    test('blocked senders are hidden until they are unblocked', () async {
      Message from(String id, String sender) => Message.fromJson({
            'id': id,
            'from': {'address': sender},
          });
      container.read(accountProvider.notifier).state =
          AccountState(account: account('a'));
      when(mockApiClient.getMessages()).thenAnswer(
        (_) async => [from('1', 'Spam@example.com'), from('2', 'ok@x.com')],
      );
      final notifier = container.read(messagesProvider.notifier);
      final blocked = container.read(blockedSendersProvider.notifier);
      List<String> ids() => [
            for (final m in container.read(messagesProvider).messages) m.id,
          ];

      await notifier.loadMessages();
      expect(ids(), hasLength(2));
      await blocked.block('spam@EXAMPLE.com ');
      expect(ids(), ['2']);
      await notifier.refresh();
      expect(ids(), ['2']);
      await blocked.unblock('spam@example.com');
      await pumpEventQueue();
      expect(ids(), hasLength(2));
    });

    test('emptying the inbox stops at the first failure', () async {
      final notifier = container.read(messagesProvider.notifier);
      notifier.state = MessagesState(
        messages: [message('1'), message('2'), message('3')],
      );
      when(mockApiClient.deleteMessage(any)).thenAnswer((_) async {});
      when(mockApiClient.deleteMessage('2'))
          .thenThrow(const ApiException('Offline'));

      expect(await notifier.deleteAllMessages(), isFalse);
      expect(
        container.read(messagesProvider).messages.map((m) => m.id).toSet(),
        {'2', '3'},
      );
      verifyNever(mockApiClient.deleteMessage('3'));
    });

    test('newArrivals reports only unread messages added by a refresh', () {
      final first = DateTime(2026);
      final before =
          MessagesState(messages: [message('1')], lastUpdated: first);
      final after = MessagesState(
        messages: [message('3', seen: true), message('2'), message('1')],
        lastUpdated: first.add(const Duration(seconds: 15)),
      );
      expect(newArrivals(before, after).map((m) => m.id), ['2']);
      expect(newArrivals(const MessagesState(), before), isEmpty);
      expect(
        newArrivals(before, before.copyWith(messages: after.messages)),
        isEmpty,
      );
    });

    test('a refresh does not undo local read and delete changes', () async {
      container.read(accountProvider.notifier).state =
          AccountState(account: account('a'));
      when(mockApiClient.getMessages())
          .thenAnswer((_) async => [message('1'), message('2')]);
      when(mockApiClient.markMessageAsSeen(any)).thenAnswer((_) async {});
      when(mockApiClient.deleteMessage(any)).thenAnswer((_) async {});

      final notifier = container.read(messagesProvider.notifier);
      await notifier.loadMessages();
      await notifier.markMessageAsSeen('1');
      await notifier.deleteMessage('2');
      await notifier.refresh();

      final messages = container.read(messagesProvider).messages;
      expect(messages.single.id, '1');
      expect(messages.single.seen, isTrue);
    });

    test('messages of the previous inbox are dropped after a switch', () async {
      final accounts = container.read(accountProvider.notifier);
      accounts.state = AccountState(account: account('a'));
      final slow = Completer<List<Message>>();
      when(mockApiClient.getMessages()).thenAnswer((_) => slow.future);
      final notifier = container.read(messagesProvider.notifier);
      final firstLoad = notifier.loadMessages();

      when(mockApiClient.getMessages())
          .thenAnswer((_) async => [message('from-b')]);
      accounts.state = AccountState(account: account('b'));
      await notifier.loadMessages();
      slow.complete([message('from-a')]);
      await firstLoad;

      expect(
        container.read(messagesProvider).messages.map((m) => m.id),
        ['from-b'],
      );
    });

    test('concurrent loads share one request', () async {
      container.read(accountProvider.notifier).state =
          AccountState(account: account('a'));
      when(mockApiClient.getMessages()).thenAnswer((_) async => []);
      final notifier = container.read(messagesProvider.notifier);
      await Future.wait([notifier.loadMessages(), notifier.refresh()]);
      verify(mockApiClient.getMessages()).called(1);
      expect(container.read(messagesProvider).isRefreshing, isFalse);
    });

    test('clearError should remove error from state', () {
      // Arrange
      container.read(messagesProvider.notifier).state = const MessagesState(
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
