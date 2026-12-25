import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghosthub/models/account.dart';
import 'package:ghosthub/models/mail_session.dart';
import 'package:ghosthub/providers/account_provider.dart';
import 'package:ghosthub/services/api_client.dart';
import 'package:mockito/mockito.dart';

import 'messages_provider_test.mocks.dart';

MailSession _session(String id) => MailSession(
      provider: MailProvider.primary,
      account: Account.fromJson({'id': id, 'address': '$id@example.com'}),
      password: 'secret',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MockApiClient api;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    api = MockApiClient();
  });

  test('created inboxes survive a restart, with the selected one active',
      () async {
    final notifier = AccountNotifier(api);
    for (final id in ['a', 'b']) {
      when(api.createInbox()).thenAnswer((_) async => _session(id));
      expect(await notifier.createAccount(), isTrue);
    }
    await notifier.selectInbox('a');

    final restarted = AccountNotifier(api);
    await restarted.loadStoredAccount();
    expect(restarted.state.inboxes.map((i) => i.id), ['b', 'a']);
    expect(restarted.state.account!.id, 'a');
    expect(restarted.state.activeInbox!.password, 'secret');
  });

  test('migrates the inbox saved by version 1.0.0', () async {
    FlutterSecureStorage.setMockInitialValues({
      'account_id': 'old',
      'email_address': 'old@example.com',
      'account_password': 'pw',
      'auth_token': 'jwt',
    });
    for (var start = 0; start < 2; start++) {
      final notifier = AccountNotifier(api);
      await notifier.loadStoredAccount();
      expect(notifier.state.account!.address, 'old@example.com');
      expect(notifier.state.activeInbox!.password, 'pw');
    }
  });

  test('a failed creation keeps existing inboxes', () async {
    final notifier = AccountNotifier(api);
    when(api.createInbox()).thenAnswer((_) async => _session('a'));
    await notifier.createAccount();
    when(api.createInbox()).thenThrow(const ApiException('Offline'));

    expect(await notifier.createAccount(), isFalse);
    expect(notifier.state.account!.id, 'a');
    expect(notifier.state.error, 'Offline');
  });

  test('deleting all inboxes keeps those the server refused', () async {
    final notifier = AccountNotifier(api);
    for (final id in ['a', 'b']) {
      when(api.createInbox()).thenAnswer((_) async => _session(id));
      await notifier.createAccount();
    }
    var calls = 0;
    when(api.deleteInbox(any)).thenAnswer((_) async {
      if (++calls == 1) throw const ApiException('Offline');
    });

    expect(await notifier.deleteAllInboxes(), isFalse);
    expect(notifier.state.inboxes.map((i) => i.id), ['b']);
    expect(await notifier.deleteAllInboxes(), isTrue);
    expect(notifier.state.account, isNull);
  });

  test('a backup restores inboxes on another device', () async {
    final notifier = AccountNotifier(api);
    for (final id in ['a', 'b']) {
      when(api.createInbox()).thenAnswer((_) async => _session(id));
      await notifier.createAccount();
    }
    await notifier.renameInbox('a', 'Shop');
    final backup = notifier.exportInboxes();
    expect(await notifier.importInboxes(backup), 0);

    FlutterSecureStorage.setMockInitialValues({});
    final other = AccountNotifier(api);
    expect(await other.importInboxes('$backup\n'), 2);
    expect(other.state.account!.id, 'b');
    expect(other.state.inboxes.last.label, 'Shop');
    expect(other.state.inboxes.last.password, 'secret');
  });

  test('rejects text that is not a usable backup', () async {
    final notifier = AccountNotifier(api);
    final tooMany = [for (var i = 0; i < 11; i++) _session('$i').toJson()];
    for (final text in [
      '',
      'hello',
      '[]',
      '{"inboxes":[]}',
      '{"ghosthub":1,"inboxes":[{}]}',
      json.encode({'ghosthub': 1, 'inboxes': tooMany}),
    ]) {
      await expectLater(
        notifier.importInboxes(text),
        throwsA(isA<ApiException>()),
        reason: text,
      );
    }
    expect(notifier.state.inboxes, isEmpty);
  });

  test('inbox labels survive a restart', () async {
    final notifier = AccountNotifier(api);
    when(api.createInbox()).thenAnswer((_) async => _session('a'));
    await notifier.createAccount();
    await notifier.renameInbox('a', ' Newsletter ');

    final restarted = AccountNotifier(api);
    await restarted.loadStoredAccount();
    expect(restarted.state.activeInbox!.label, 'Newsletter');
  });

  test('deleting activates the next inbox', () async {
    final notifier = AccountNotifier(api);
    for (final id in ['a', 'b']) {
      when(api.createInbox()).thenAnswer((_) async => _session(id));
      await notifier.createAccount();
    }
    when(api.deleteInbox(any)).thenAnswer((_) async {});
    await notifier.deleteAccount();
    expect(notifier.state.account!.id, 'a');
    await notifier.deleteAccount();
    expect(notifier.state.account, isNull);
  });
}
