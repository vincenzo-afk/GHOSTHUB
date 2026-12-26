import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghosthub/models/phone_order.dart';
import 'package:ghosthub/services/api_exception.dart';
import 'package:ghosthub/services/phone_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const offer = PhoneOffer(productId: '87', maxCents: 24);

  late List<http.Request> requests;
  late http.Response Function(http.Request) reply;

  http.Client client() => MockClient((request) async {
        requests.add(request);
        return reply(request);
      });
  http.Response ok(Object body, [int status = 200]) =>
      http.Response(json.encode(body), status);

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'smspool_api_key': 'pool-key',
      'smscode_api_key': 'code-key',
    });
    requests = [];
  });

  Future<void> expectError(Future<Object?> call, String text) => expectLater(
        call,
        throwsA(
          isA<ApiException>()
              .having((e) => e.message, 'message', contains(text)),
        ),
      );

  group('SMSPool', () {
    test('offers the cheapest number of each country and orders it', () async {
      reply = (request) => request.url.path == '/request/pricing'
          ? ok([
              {'country': 16, 'pool': 3, 'price': '0.02'},
              {'country': 16, 'pool': 7, 'price': '0.30'},
              {'country': 8, 'pool': 3, 'price': '0.03'},
            ])
          : ok({
              'success': 1,
              'number': 14155552671,
              'order_id': 'ABC',
              'expiration': 1790000000,
            });
      final pool = SmsPoolClient(client());
      final offers = await pool.getOffers();
      expect(
        offers.map((offer) => (offer.productId, offer.maxPrice)),
        [('16', '0.02'), ('8', '0.03')],
      );

      final order = await pool.order(offers.first, 'once');
      expect(order.number, '+14155552671');
      final sent = requests.last;
      expect(sent.headers['Idempotency-Key'], 'once');
      expect(sent.bodyFields, {
        'key': 'pool-key',
        'country': '16',
        'service': '817',
        'max_price': '0.02',
        'pricing_option': '0',
        'quantity': '1',
      });
    });

    test('reads messages of active and earlier numbers once', () async {
      Map<String, Object> item(String id, String status, String code) => {
            'order_code': id,
            'phonenumber': '1234567890',
            'service': 'Acme',
            'short_name': 'US',
            'status': status,
            'code': code,
            'full_code': code == '0' ? '' : 'Your code: $code',
            'expiry': 1790000000,
          };
      reply = (request) => ok(
            request.url.path == '/request/active'
                ? [item('A', 'pending', '0')]
                : [
                    item('A', 'pending', '0'),
                    item('B', 'completed', '4821'),
                    item('C', 'refunded', '0'),
                  ],
          );
      final orders = await SmsPoolClient(client()).getOrders();
      expect(orders.map((o) => o.id), ['A', 'B', 'C']);
      expect(orders.map((o) => o.status), [
        PhoneOrderStatus.waiting,
        PhoneOrderStatus.received,
        PhoneOrderStatus.ended,
      ]);
      expect(orders[0].code, isNull);
      expect(orders[1].code, '4821');
      expect(orders[1].message, 'Your code: 4821');
    });

    test('explains why a number cannot be ordered', () async {
      final pool = SmsPoolClient(client());
      reply = (_) => ok({
            'success': 0,
            'message': '<p>Pool <b>Foxtrot</b>: Insufficient balance</p>',
          }, 422);
      await expectError(pool.order(offer, 'k'), 'no money left');
      reply = (_) => ok({'success': 0, 'type': 'OUT_OF_STOCK'}, 422);
      await expectError(pool.order(offer, 'k'), 'No number is available');
      reply = (_) => ok({'success': 0, 'type': 'INVALID_KEY'}, 401);
      await expectError(pool.getOffers(), 'did not accept');
      // A refusal is final, so nothing was sent twice.
      expect(requests, hasLength(3));
    });
  });

  group('SMSCode', () {
    test('offers available numbers, with the price rounded up', () async {
      reply = (request) => request.url.path.endsWith('/products')
          ? ok({
              'success': true,
              'data': [
                {
                  'available': 0,
                  'catalog_product_id': 1,
                  'price': {'amount': '0.0010'},
                },
                {
                  'available': 5,
                  'catalog_product_id': 87,
                  'price': {'amount': '0.1231'},
                },
              ],
            })
          : ok({
              'success': true,
              'data': {
                'orders': [
                  {
                    'id': 1002,
                    'status': 'ACTIVE',
                    'phone_number': '+6281234567891',
                  },
                ],
              },
            });
      final code = SmsCodeClient(client());
      final offers = await code.getOffers();
      final order = await code.order(offers.single, 'once');
      expect(order.number, '+6281234567891');
      expect(order.isWaiting, isTrue);
      expect(requests.last.headers['Authorization'], 'Bearer code-key');
      expect(json.decode(requests.last.body), {
        'catalog_product_id': 87,
        'max_price': '0.13',
        'quantity': 1,
      });
    });

    test('shows a message without a code', () async {
      reply = (_) => ok({
            'success': true,
            'data': [
              {
                'id': 1,
                'status': 'OTP_RECEIVED',
                'phone_number': '+62811',
                'otp_code': null,
                'otp_message': 'Tap &amp; go',
                'otp_message_decoded': 'Tap & go',
              },
              {'id': 2, 'status': 'EXPIRED', 'phone_number': '+62812'},
            ],
          });
      final orders = await SmsCodeClient(client()).getOrders();
      expect(orders[0].status, PhoneOrderStatus.received);
      expect(orders[0].message, 'Tap & go');
      expect(orders[1].status, PhoneOrderStatus.ended);
    });
  });

  test('repeats a purchase without an answer with the same key', () async {
    reply = (_) => throw http.ClientException('lost');
    await expectLater(
      SmsCodeClient(client()).order(offer, 'once'),
      throwsA(isA<OrderUncertainException>()),
    );
    expect(requests, hasLength(3));
    expect(requests.map((r) => r.headers['Idempotency-Key']), everyElement('once'));
    expect(requests.map((r) => r.body).toSet(), hasLength(1));

    requests.clear();
    await expectError(SmsCodeClient(client()).getOffers(), 'reach the service');
    expect(requests, hasLength(1));
  });

  test('sends nothing without a key', () async {
    FlutterSecureStorage.setMockInitialValues({});
    await expectError(SmsPoolClient(client()).getOffers(), 'Add your API key');
    expect(requests, isEmpty);
  });
}
