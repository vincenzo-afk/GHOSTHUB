import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghosthub/config/app_config.dart';
import 'package:ghosthub/providers/phone_provider.dart';
import 'package:ghosthub/screens/phone_screen.dart';
import 'package:ghosthub/theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late List<String> paths;
  late List<Map<String, Object>> active;

  http.Response reply(http.Request request) {
    paths.add(request.url.path);
    return http.Response(
      json.encode(switch (request.url.path) {
        '/request/balance' => {'balance': '5.00'},
        '/request/active' => active,
        '/request/history' => <Object>[],
        '/country/retrieve_all' => [
            {'ID': 1, 'name': 'United States'},
            {'ID': 2, 'name': 'United Kingdom'},
          ],
        '/service/retrieve_all' => [
            {'ID': 9, 'name': 'Acme'},
          ],
        '/request/price' => {'price': '0.24'},
        '/v2/balance' => {
            'success': true,
            'data': {
              'balance': {'amount': '1.00'},
            },
          },
        '/v2/orders' => {'success': true, 'data': <Object>[]},
        '/v2/catalog/countries' => {
            'success': true,
            'data': [
              {'id': 77, 'name': 'United Kingdom'},
            ],
          },
        '/v2/catalog/services' => {
            'success': true,
            'data': [
              {'id': 5, 'name': 'ACME'},
            ],
          },
        '/v2/catalog/products' => {
            'success': true,
            'data': [
              {
                'catalog_product_id': 31,
                'available': 4,
                'price': {'amount': '0.10'},
              },
            ],
          },
        '/purchase/sms' => {
            'success': 1,
            'number': 447700900123,
            'order_id': 'ABC',
          },
        _ => {'success': 0},
      }),
      200,
    );
  }

  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          phoneHttpClientProvider.overrideWithValue(
            MockClient((request) async => reply(request)),
          ),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const PhoneScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    paths = [];
    active = [];
  });

  testWidgets('asks for a key before it contacts a service', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    await start(tester);
    expect(find.text('Add your API key'), findsOneWidget);
    expect(paths, isEmpty);
  });

  testWidgets('needs no key from the user when one is built in', (
    tester,
  ) async {
    final none = AppConfig.builtInKeys;
    AppConfig.builtInKeys = const {AppConfig.smsPoolKeyKey: 'shared'};
    addTearDown(() => AppConfig.builtInKeys = none);
    FlutterSecureStorage.setMockInitialValues({});
    await start(tester);
    expect(find.text('Add your API key'), findsNothing);
    expect(find.textContaining('Balance'), findsNothing);
    expect(find.text('Country'), findsOneWidget);
    expect(paths, contains('/request/active'));
  });

  testWidgets('offers a lower price at the other service', (tester) async {
    FlutterSecureStorage.setMockInitialValues({
      'smspool_api_key': 'key',
      'smscode_api_key': 'key',
    });
    await start(tester);
    await tester.tap(find.text('Country'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('United Kingdom'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('App or website'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Acme'));
    await tester.pumpAndSettle();
    expect(find.text('Get a number for up to \$0.24'), findsOneWidget);

    await tester.tap(find.text('Cheaper at SMSCode: up to \$0.10'));
    await tester.pumpAndSettle();
    expect(find.text('Get a number for up to \$0.10'), findsOneWidget);
    expect(find.text('ACME'), findsOneWidget);
    expect(find.textContaining('Cheaper'), findsNothing);
  });

  testWidgets('pays for a number only after confirmation and shows its SMS', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({'smspool_api_key': 'key'});
    await start(tester);
    expect(find.text('Balance: \$5.00'), findsOneWidget);

    await tester.tap(find.text('Country'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'kingdom');
    await tester.pumpAndSettle();
    expect(find.text('United States'), findsNothing);
    await tester.tap(find.text('United Kingdom'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('App or website'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Acme'));
    await tester.pumpAndSettle();

    final buy = find.text('Get a number for up to \$0.24');
    await tester.tap(buy);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(paths, isNot(contains('/purchase/sms')));

    Map<String, Object> order(String status, String code) => {
          'order_code': 'ABC',
          'phonenumber': '447700900123',
          'status': status,
          'code': code,
          'full_code': code == '0' ? '' : 'Acme code: $code',
          'expiry': DateTime.now()
                  .add(const Duration(minutes: 15))
                  .millisecondsSinceEpoch ~/
              1000,
        };
    active = [order('pending', '0')];
    await tester.tap(buy);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pay and get number'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(paths.where((path) => path == '/purchase/sms'), hasLength(1));
    expect(find.text('+447700900123'), findsOneWidget);
    expect(find.text('Waiting for an SMS'), findsOneWidget);

    active = [order('completed', '4821')];
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('New SMS for +447700900123'), findsOneWidget);
    expect(find.text('4821'), findsOneWidget);
    expect(find.text('Acme code: 4821'), findsOneWidget);
    expect(find.text('Acme, United Kingdom'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    // The choice is there again, and the price is only asked for on request.
    active = [];
    paths.clear();
    await start(tester);
    expect(find.text('United Kingdom'), findsOneWidget);
    expect(find.text('Acme'), findsOneWidget);
    expect(paths, isNot(contains('/request/price')));
    await tester.tap(find.text('Check the price'));
    await tester.pumpAndSettle();
    expect(buy, findsOneWidget);
  });
}
