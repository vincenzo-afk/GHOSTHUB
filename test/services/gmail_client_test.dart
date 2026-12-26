import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghosthub/models/mail_session.dart';
import 'package:ghosthub/services/api_client.dart';
import 'package:ghosthub/utils/gmail_variations.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<http.Request> requests;
  late int listings;
  late int status;

  http.Response reply(http.Request request) {
    requests.add(request);
    if (status != 200) return http.Response('{}', status);
    switch (request.url.path) {
      case '/generate-email':
        return http.Response('{"email":"j.doe@gmail.com"}', 200);
      case '/inbox':
        listings++;
        return http.Response(
          json.encode([
            for (final subject in ['Code', 'News'])
              {
                // The service renews the ids with every response.
                'id': '$subject-$listings',
                'from': '"Acme Inc" <hi@acme.com>',
                'subject': subject,
                'date': 1790000000,
              },
          ]),
          200,
        );
      default:
        final id = request.url.queryParameters['id']!;
        if (!id.endsWith('-$listings')) return http.Response('<html>', 500);
        return http.Response(
          json.encode({
            'from': '"Acme Inc" <hi@acme.com>',
            'subject': id.split('-').first,
            'date': 1790000000,
            'content': '<p>Your code is 482913</p>',
          }),
          200,
        );
    }
  }

  ApiClient client() => ApiClient(
        httpClient: MockClient((request) async => reply(request)),
      );

  Future<(ApiClient, MailSession)> open() async {
    final api = client();
    final inbox = await api.createGmailInbox(GmailStyle.dots);
    api.useSession(inbox);
    return (api, inbox);
  }

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'gmail_api_key': 'my-key'});
    requests = [];
    listings = 0;
    status = 200;
  });

  test('creates an address with the key of the user', () async {
    final (_, inbox) = await open();
    expect(inbox.address, 'j.doe@gmail.com');
    expect(inbox.isCheckedManually, isTrue);
    expect(requests.single.headers['x-rapidapi-key'], 'my-key');
    expect(requests.single.url.host, 'gmailnator.p.rapidapi.com');
    expect(json.decode(requests.single.body), {
      'options': [3],
    });
    final copy = MailSession.fromJson(
      json.decode(json.encode(inbox.toJson())) as Map<String, dynamic>,
    );
    expect(copy.isGmail, isTrue);
  });

  test('messages keep their id and can be opened after a refresh', () async {
    final (api, _) = await open();
    final first = await api.getMessages();
    final second = await api.getMessages();
    expect(second.map((m) => m.id), first.map((m) => m.id));
    expect(first.first.senderName, 'Acme Inc');
    expect(first.first.from.address, 'hi@acme.com');

    final message = await api.getMessage(first.first.id);
    expect(message.id, first.first.id);
    expect(message.verificationCode, '482913');
  });

  test('lists the inbox again when an id has expired', () async {
    final (api, _) = await open();
    final id = (await api.getMessages()).first.id;
    listings++;
    expect((await api.getMessage(id)).subject, 'Code');
  });

  test('remembers read and deleted messages after a restart', () async {
    final (api, inbox) = await open();
    final [code, news] = await api.getMessages();
    await api.markMessageAsSeen(code.id);
    await api.deleteMessage(news.id);

    final restarted = client()..useSession(inbox);
    final left = await restarted.getMessages();
    expect(left.single.id, code.id);
    expect(left.single.seen, isTrue);

    await restarted.deleteInbox(inbox);
    expect(await restarted.getMessages(), hasLength(2));
  });

  test('explains a missing key, a refused key and a used up plan', () async {
    Future<void> expectError(Pattern text) => expectLater(
          client().createGmailInbox(GmailStyle.plus),
          throwsA(
            isA<ApiException>()
                .having((e) => e.message, 'message', contains(text)),
          ),
        );
    status = 403;
    await expectError('did not accept');
    status = 429;
    await expectError('no more requests');
    // Repeating a request would use up the plan faster.
    expect(requests, hasLength(2));

    FlutterSecureStorage.setMockInitialValues({});
    await expectError('Add your Gmail API key');
    expect(requests, hasLength(2));
  });
}
