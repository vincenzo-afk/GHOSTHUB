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
  late Map<String, Object?> order;
  late bool hasMoney;
  late List<(int, String)> freeSms;

  http.Response freeReply() => http.Response(
        json.encode({
          'countries': [
            {'country': 45},
          ],
          'numbers': {
            '111': {'full_number': '45111', 'is_archive': false},
          },
          'messages': {
            'country': 45,
            'number': '111',
            'data': [
              for (final (id, text) in freeSms.reversed)
                {
                  'id': id,
                  'text': text,
                  'in_number': 'Acme',
                  'created_at': DateTime.now().toUtc().toIso8601String(),
                },
            ],
          },
        }),
        200,
      );

  http.Response reply(http.Request request) {
    final path = request.url.path;
    if (path == '/api/getFreeList') return freeReply();
    paths.add(path);
    if (path == '/v2/orders/create' && !hasMoney) {
      return http.Response(
        '{"success":false,"error":{"code":"INSUFFICIENT_BALANCE"}}',
        402,
      );
    }
    return http.Response(
      json.encode({
        'success': true,
        'data': switch (path) {
          '/v2/catalog/products' => [
              {
                'catalog_product_id': 31,
                'available': 4,
                'price': {'amount': '0.0044'},
              },
            ],
          '/v2/orders/create' => {
              'orders': [order],
            },
          _ => [order],
        },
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
    FlutterSecureStorage.setMockInitialValues({});
    paths = [];
    hasMoney = true;
    freeSms = [(1, 'Code for a stranger: 9999')];
    order = {'id': 7, 'status': 'ACTIVE', 'phone_number': '+447700900123'};
    final none = AppConfig.builtInKeys;
    AppConfig.builtInKeys = const {AppConfig.smsCodeKeyKey: 'shared'};
    addTearDown(() => AppConfig.builtInKeys = none);
  });

  testWidgets('one press shows a number, and then its SMS', (tester) async {
    await start(tester);
    expect(paths, isEmpty);

    await tester.tap(find.text('Get a private number'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(paths.where((path) => path == '/v2/orders/create'), hasLength(1));
    expect(find.text('+447700900123'), findsOneWidget);
    expect(find.text('Waiting for an SMS...'), findsOneWidget);
    expect(find.textContaining(r'$'), findsNothing);

    order = {
      ...order,
      'status': 'OTP_RECEIVED',
      'otp_code': '4821',
      'otp_message': 'Acme code: 4821',
    };
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('4821'), findsOneWidget);
    expect(find.text('Acme code: 4821'), findsOneWidget);
    expect(find.text('Waiting for an SMS...'), findsNothing);
  });

  testWidgets('says when there is no money for a number', (tester) async {
    hasMoney = false;
    await start(tester);
    await tester.tap(find.text('Get a private number'));
    await tester.pumpAndSettle();
    expect(find.textContaining('no money left'), findsOneWidget);
  });

  testWidgets('a free number shows its own new SMS and can be removed', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.text('Get a free number'));
    await tester.pumpAndSettle();
    expect(find.text('+45111'), findsOneWidget);
    expect(find.text('Waiting for an SMS...'), findsOneWidget);
    expect(find.textContaining('stranger'), findsNothing);
    expect(find.textContaining('Anyone can read'), findsOneWidget);

    freeSms.add((2, 'Your code is 4821'));
    await tester.pump(AppConfig.freeNumberPollingInterval);
    await tester.pumpAndSettle();
    expect(find.text('4821'), findsOneWidget);
    expect(find.text('Your code is 4821'), findsOneWidget);
    expect(find.text('New SMS for +45111'), findsOneWidget);
    expect(find.textContaining('stranger'), findsNothing);

    await tester.tap(find.byTooltip('Remove number'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('+45111'), findsNothing);
  });

  testWidgets('offers only free numbers without a key', (tester) async {
    AppConfig.builtInKeys = const {};
    await start(tester);
    expect(find.text('Get a free number'), findsOneWidget);
    expect(find.text('Get a private number'), findsNothing);
    expect(paths, isEmpty);
  });
}
