import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghosthub/models/message.dart';
import 'package:ghosthub/providers/saved_messages_provider.dart';
import 'package:ghosthub/services/api_exception.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  Message message(String id, {String account = 'a'}) => Message.fromJson({
        'id': id,
        'accountId': account,
        'subject': 'Subject $id',
        'from': {'address': 'x@example.com', 'name': 'X'},
        'html': ['<p>Body $id</p>'],
        'createdAt': '2026-01-01T12:00:00Z',
      });

  test('saved messages survive a restart with their body', () async {
    final notifier = SavedMessagesNotifier();
    await notifier.save(message('1'));
    await notifier.save(message('1'));
    await notifier.save(message('1', account: 'b'));

    final restarted = SavedMessagesNotifier();
    await pumpEventQueue();
    expect(restarted.state, hasLength(2));
    expect(restarted.state.last.plainText, 'Body 1');
    expect(restarted.state.last.senderName, 'X');
    expect(restarted.state.last.createdAt.toUtc(), DateTime.utc(2026, 1, 1, 12));

    await restarted.remove(message('1'));
    expect(restarted.state.single.accountId, 'b');
  });

  test('refuses more than 50 messages', () async {
    final notifier = SavedMessagesNotifier();
    for (var i = 0; i < 50; i++) {
      await notifier.save(message('$i'));
    }
    await expectLater(notifier.save(message('x')), throwsA(isA<ApiException>()));
    expect(notifier.state, hasLength(50));
  });

  test('does not overwrite data it cannot read', () async {
    FlutterSecureStorage.setMockInitialValues({'saved_messages': 'damaged'});
    final notifier = SavedMessagesNotifier();
    await expectLater(notifier.save(message('1')), throwsA(isA<ApiException>()));
    expect(await const FlutterSecureStorage().read(key: 'saved_messages'),
        'damaged');
  });
}
