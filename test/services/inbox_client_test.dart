import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghosthub/models/account.dart';
import 'package:ghosthub/models/mail_session.dart';
import 'package:ghosthub/services/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _json(Object body, [int status = 200]) => http.Response.bytes(
      utf8.encode(json.encode(body)),
      status,
    );

void main() {
  final session = MailSession(
    provider: MailProvider.primary,
    account: Account.fromJson({'id': 'acc', 'address': 'me@example.com'}),
    password: 'secret',
    token: 'old',
  );

  test('reads the HTML part list and excerpt of a message', () async {
    final api = ApiClient(
      httpClient: MockClient(
        (_) async => _json({
          'id': '1',
          'intro': 'Héllo',
          'html': ['<p>One</p>', '<p>Two</p>'],
        }),
      ),
    );
    final message = await api.getMessage('1');
    expect(message.html, '<p>One</p>\n<p>Two</p>');
    expect(message.preview, 'Héllo');
  });

  test('marks messages as read with the content type the API requires',
      () async {
    late http.Request sent;
    final api = ApiClient(
      httpClient: MockClient((request) async {
        sent = request;
        return _json({'seen': true});
      }),
    );
    await api.markMessageAsSeen('1');
    expect(sent.method, 'PATCH');
    expect(sent.headers['Content-Type'], contains('merge-patch+json'));
  });

  test('reads another inbox and renews its token only once', () async {
    final requests = <String>[];
    final api = ApiClient(
      httpClient: MockClient((request) async {
        final token = request.headers['Authorization'];
        requests.add('${request.url.path} $token');
        if (request.url.path == '/token') return _json({'token': 'new'});
        return token == 'Bearer new'
            ? _json([
                {'id': '1'},
                {'id': '2', 'isDeleted': true},
              ])
            : _json({'message': 'Expired JWT Token'}, 401);
      }),
    )..setAuthToken('current');

    expect(await api.getRecentMessages(session), hasLength(1));
    expect(await api.getRecentMessages(session), hasLength(1));
    expect(requests, [
      '/messages Bearer old',
      '/token null',
      '/messages Bearer new',
      '/messages Bearer new',
    ]);
    expect(api.authToken, 'current');
  });

  test('renews an expired token once and repeats the request', () async {
    final api = ApiClient(
      httpClient: MockClient((request) async {
        if (request.url.path == '/token') return _json({'token': 'new'});
        return request.headers['Authorization'] == 'Bearer new'
            ? _json([
                {'id': '1'},
              ])
            : _json({'message': 'Expired JWT Token'}, 401);
      }),
    )..useSession(session);
    expect(await api.getMessages(), hasLength(1));
    expect(api.authToken, 'new');
  });

  test('deleting another inbox does not affect the current one', () async {
    final sent = <String>[];
    final api = ApiClient(
      httpClient: MockClient((request) async {
        sent.add('${request.url.path} ${request.headers['Authorization']}');
        return _json([]);
      }),
    )..useSession(session);
    await api.deleteInbox(
      MailSession(
        provider: MailProvider.primary,
        account: Account.fromJson({'id': 'other', 'address': 'o@example.com'}),
        token: 'other-token',
      ),
    );
    await api.getMessages();
    expect(sent, ['/accounts/other Bearer other-token', '/messages Bearer old']);
  });

  test('loads further pages when the first one is full', () async {
    final api = ApiClient(
      httpClient: MockClient((request) async {
        final page = int.parse(request.url.queryParameters['page']!);
        final count = page == 1 ? 30 : 5;
        return _json([
          for (var i = 0; i < count; i++) {'id': '$page-$i'},
        ]);
      }),
    )..useSession(session);
    expect(await api.getMessages(), hasLength(35));
  });

  group('without primary domains', () {
    var sessionExpired = false;
    late ApiClient api;

    setUp(() {
      sessionExpired = false;
      api = ApiClient(
        httpClient: MockClient((request) async {
          if (request.url.path == '/domains') return _json([]);
          final query = request.url.queryParameters;
          switch (query['f']) {
            case 'set_email_user':
              sessionExpired = false;
              return _json({
                'email_addr': '${query['email_user']}@fallback.example',
                'sid_token': 'sid',
              });
            case 'get_email_list':
              if (sessionExpired) return _json({'stats': <String, int>{}});
              return _json({
                'list': [
                  {'mail_id': 1, 'mail_timestamp': 0, 'mail_from': 'welcome'},
                  {
                    'mail_id': 7,
                    'mail_timestamp': '1700000000',
                    'mail_from': 'a@example.com',
                    'mail_subject': 'It&#039;s here',
                    'mail_excerpt': 'Code: 445566',
                    'mail_read': 0,
                  },
                ],
              });
          }
          return _json({});
        }),
      );
    });

    test('creates an inbox on the fallback service', () async {
      final inbox = await api.createInbox();
      expect(inbox.isShortLived, isTrue);
      expect(inbox.address, matches(r'^[a-z0-9]{16}@fallback\.example$'));
    });

    test('lists fallback messages, also after the session expired', () async {
      api.useSession(await api.createInbox(username: 'ghost'));
      sessionExpired = true;
      final message = (await api.getMessages()).single;
      expect(message.id, '7');
      expect(message.subject, "It's here");
      expect(message.verificationCode, '445566');
      expect(message.seen, isFalse);
    });
  });

  test('a brief outage of the fallback service is retried', () async {
    var claims = 0;
    final api = ApiClient(
      httpClient: MockClient((request) async {
        if (request.url.path == '/domains') return _json([]);
        if (++claims == 1) return _json({}, 503);
        return _json({'email_addr': 'x@fallback.example', 'sid_token': 's'});
      }),
    );
    expect((await api.createInbox()).address, 'x@fallback.example');
    expect(claims, 2);
  });

  test('a taken custom name is reported instead of using the fallback', () {
    final api = ApiClient(
      httpClient: MockClient(
        (request) async => request.url.path == '/domains'
            ? _json([
                {'id': '1', 'domain': 'example.com', 'isActive': true},
              ])
            : _json({'detail': 'address: already used'}, 422),
      ),
    );
    expect(
      api.createInbox(username: 'taken'),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 422)),
    );
  });
}
