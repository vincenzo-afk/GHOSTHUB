import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghosthub/config/app_config.dart';
import 'package:ghosthub/providers/free_number_provider.dart';
import 'package:ghosthub/screens/phone_screen.dart';
import 'package:ghosthub/theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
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

  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          phoneHttpClientProvider.overrideWithValue(
            MockClient((_) async => freeReply()),
          ),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const PhoneScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    freeSms = [(1, 'Code for a stranger: 9999')];
  });

  testWidgets('a number shows its own new SMS and can be removed', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.text('Get a free number'));
    await tester.pumpAndSettle();
    expect(find.text('+45111'), findsOneWidget);
    expect(find.text('Waiting for an SMS...'), findsOneWidget);
    expect(find.textContaining('stranger'), findsNothing);
    expect(find.textContaining('Anyone can read'), findsOneWidget);
    expect(find.textContaining('private'), findsNothing);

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
}
