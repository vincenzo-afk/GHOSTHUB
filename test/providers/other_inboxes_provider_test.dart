import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghosthub/models/account.dart';
import 'package:ghosthub/models/mail_session.dart';
import 'package:ghosthub/models/message.dart';
import 'package:ghosthub/providers/account_provider.dart';
import 'package:ghosthub/providers/blocked_senders_provider.dart';
import 'package:ghosthub/providers/other_inboxes_provider.dart';
import 'package:mockito/mockito.dart';

import 'messages_provider_test.mocks.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockApiClient api;
  late ProviderContainer container;
  late Map<String, List<Message>> mail;

  Message message(String id, {String from = 'x@acme.com', bool seen = false}) =>
      Message.fromJson({
        'id': id,
        'from': {'address': from},
        'seen': seen,
      });

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    api = MockApiClient();
    mail = {'a': [], 'b': [], 'c': []};
    when(api.getRecentMessages(any)).thenAnswer((call) async {
      final id = (call.positionalArguments.single as MailSession).id;
      return mail[id] ?? (throw Exception('gone'));
    });
    container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(api)],
    );
    for (final id in ['a', 'b', 'c']) {
      when(api.createInbox()).thenAnswer(
        (_) async => MailSession(
          provider: MailProvider.fallback,
          account: Account.fromJson({'id': id, 'address': '$id@example.com'}),
        ),
      );
      await container.read(accountProvider.notifier).createAccount();
    }
  });
  tearDown(() => container.dispose());

  test('counts unread mail in the inboxes that are not open', () async {
    mail['a'] = [message('1'), message('2', seen: true), message('3')];
    container.read(otherInboxesProvider);
    await pumpEventQueue();
    expect(container.read(otherInboxesProvider), {'a': 2, 'b': 0});
  });

  test('ignores blocked senders and inboxes that cannot be read', () async {
    mail['a'] = [message('1', from: 'spam@acme.com'), message('2')];
    mail.remove('b');
    await container
        .read(blockedSendersProvider.notifier)
        .block('spam@acme.com');
    container.read(otherInboxesProvider);
    await pumpEventQueue();
    expect(container.read(otherInboxesProvider), {'a': 1});
  });

  test('follows the open inbox', () async {
    mail['a'] = [message('1')];
    container.read(otherInboxesProvider);
    await pumpEventQueue();
    await container.read(accountProvider.notifier).selectInbox('a');
    expect(container.read(otherInboxesProvider).containsKey('a'), isFalse);
    await pumpEventQueue();
    expect(container.read(otherInboxesProvider), {'b': 0, 'c': 0});
  });

  test('drops a response for an inbox that was opened meanwhile', () async {
    final response = Completer<List<Message>>();
    when(api.getRecentMessages(any)).thenAnswer((_) => response.future);
    container.read(otherInboxesProvider);
    await container.read(accountProvider.notifier).selectInbox('b');
    when(api.getRecentMessages(any)).thenThrow(Exception('offline'));
    response.complete([message('1')]);
    await pumpEventQueue();
    expect(container.read(otherInboxesProvider), isEmpty);
  });

  test('does not check while the app is hidden', () async {
    container.read(otherInboxesProvider);
    await pumpEventQueue();
    clearInteractions(api);
    container.read(otherInboxesProvider.notifier).setForeground(false);
    await pumpEventQueue();
    verifyNever(api.getRecentMessages(any));
    container.read(otherInboxesProvider.notifier).setForeground(true);
    await pumpEventQueue();
    verify(api.getRecentMessages(any)).called(2);
  });
}
