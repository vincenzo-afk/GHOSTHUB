import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghosthub/config/app_config.dart';
import 'package:ghosthub/providers/free_number_provider.dart';
import 'package:ghosthub/services/free_number_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Messages by country and local number, newest first.
  late Map<int, Map<String, List<Map<String, Object?>>>> service;
  late int requests;
  late bool isOffline;
  late FreeNumberNotifier notifier;

  Map<String, Object?> sms(int id, String text, {Duration? age}) => {
        'id': id,
        'text': text,
        'in_number': 'Acme',
        'code': '-',
        'created_at': DateTime.now()
            .toUtc()
            .subtract(age ?? const Duration(minutes: 5))
            .toIso8601String(),
      };

  // Behaves like the real one, which replaces what it does not know.
  Future<http.Response> reply(http.Request request) async {
    requests++;
    if (isOffline) throw http.ClientException('offline');
    final query = request.url.queryParameters;
    final wanted = int.tryParse(query['country'] ?? '');
    final country =
        service.containsKey(wanted) ? wanted! : service.keys.first;
    final numbers = service[country]!;
    final number = numbers.containsKey(query['number'])
        ? query['number']!
        : numbers.keys.first;
    return http.Response.bytes(
      utf8.encode(
        json.encode({
          'response': 1,
          'countries': [
            for (final code in service.keys) {'country': code},
          ],
          'numbers': {
            for (final local in numbers.keys)
              local: {'full_number': '$country$local', 'is_archive': false},
          },
          'messages': {
            'country': country,
            'number': number,
            'data': numbers[number],
          },
        }),
      ),
      200,
    );
  }

  FreeNumberNotifier create() =>
      FreeNumberNotifier(FreeNumberClient(MockClient(reply)));

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    service = {
      45: {
        '111': [sms(7, 'Code for a stranger: 9999')],
      },
    };
    requests = 0;
    isOffline = false;
    notifier = create();
  });
  tearDown(() => notifier.dispose());

  test('shows only messages that arrive after taking a number', () async {
    final number = await notifier.take();
    expect(number!.fullNumber, '+45111');
    await notifier.refresh();
    expect(notifier.state.numbers.single.messages, isEmpty);

    service[45]!['111']!.insert(0, sms(8, 'Your code is 4821 &amp; more'));
    await notifier.refresh();
    final message = notifier.state.numbers.single.messages.single;
    expect(message.code, '4821');
    expect(message.text, 'Your code is 4821 & more');
    expect(message.sender, 'Acme');

    // Newer messages push it out of the answer, but not out of the inbox.
    service[45]!['111'] = [sms(9, 'Something else')];
    await notifier.refresh();
    expect(
      [for (final sms in notifier.state.numbers.single.messages) sms.id],
      [9, 8],
    );
  });

  test('prefers a number that still receives messages', () async {
    service = {
      for (var i = 1; i <= 3; i++)
        i: {
          '1': [sms(1, 'old', age: const Duration(days: 9))],
        },
      4: {
        '1': [sms(1, 'new')],
      },
    };
    expect((await notifier.take())!.country, 4);
  });

  test('takes different numbers and keeps the newest', () async {
    service = {
      for (var i = 1; i <= 5; i++)
        i: {
          '1': [sms(1, 'x')],
        },
    };
    for (var i = 0; i < 4; i++) {
      expect(await notifier.take(), isNotNull);
    }
    final numbers = {for (final n in notifier.state.numbers) n.fullNumber};
    expect(numbers, hasLength(AppConfig.maxFreeNumbers));
  });

  test('keeps the numbers after a restart until they are removed', () async {
    final taken = await notifier.take();
    service[45]!['111']!.insert(0, sms(8, 'Your code is 4821'));
    notifier.dispose();
    notifier = create();
    await notifier.refresh();
    expect(notifier.state.numbers.single.messages.single.code, '4821');

    // They are there without a connection, too.
    notifier.dispose();
    isOffline = true;
    notifier = create();
    await notifier.refresh();
    final kept = notifier.state.numbers.single.messages.single;
    expect((kept.code, kept.sender), ('4821', 'Acme'));
    expect(kept.createdAt, isNotNull);
    isOffline = false;

    await notifier.remove(taken!);
    notifier.dispose();
    notifier = create();
    await notifier.refresh();
    expect(notifier.state.numbers, isEmpty);
  });

  test('marks a number that the service replaced', () async {
    await notifier.take();
    service[45] = {
      '222': [sms(9, 'Your code is 1234')],
    };
    await notifier.refresh();
    expect(notifier.state.numbers.single.isGone, isTrue);
    expect(notifier.state.numbers.single.messages, isEmpty);
  });

  test('removes what paid numbers left behind', () async {
    FlutterSecureStorage.setMockInitialValues({
      'phone_titles': '[]',
      'smscode_api_key': 'old',
      'theme_mode': 'dark',
    });
    await notifier.refresh();
    expect(
      await const FlutterSecureStorage().readAll(),
      {'theme_mode': 'dark'},
    );
  });

  test('explains a failure and keeps what is there', () async {
    await notifier.take();
    isOffline = true;
    expect(await notifier.take(), isNull);
    expect(notifier.state.error, contains('Could not reach'));
    expect(notifier.state.isSearching, isFalse);
    expect(notifier.state.numbers, hasLength(1));
  });

  testWidgets('checks by itself, but not while hidden', (tester) async {
    await notifier.take();
    final before = requests;
    await tester.pump(AppConfig.freeNumberPollingInterval);
    await tester.pump();
    expect(requests, greaterThan(before));

    notifier.setForeground(false);
    final hidden = requests;
    await tester.pump(const Duration(minutes: 5));
    expect(requests, hidden);
  });
}
