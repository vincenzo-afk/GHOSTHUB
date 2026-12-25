import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghosthub/main.dart';
import 'package:ghosthub/providers/update_provider.dart';
import 'package:ghosthub/services/update_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  Widget app() => ProviderScope(
        overrides: [
          appVersionProvider.overrideWith((ref) => '1.0.0'),
          updateServiceProvider.overrideWithValue(
            UpdateService(
              httpClient: MockClient(
                (_) async => http.Response(
                  '{"tag_name":"v9.0.0","body":"Better inbox","assets":[]}',
                  200,
                ),
              ),
            ),
          ),
        ],
        child: const GhosthubApp(),
      );

  testWidgets('starts on the welcome screen and offers an update',
      (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.text('Ghosthub'), findsOneWidget);
    expect(find.text('Welcome to Ghosthub'), findsOneWidget);
    expect(find.text('Generate Email'), findsOneWidget);
    expect(find.text('Version 9.0.0 is available'), findsOneWidget);
  });

  testWidgets('settings do not reveal the mail service', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -1200));
    await tester.pumpAndSettle();

    expect(find.text('About'), findsOneWidget);
    expect(find.text('Version 1.0.0'), findsOneWidget);
    expect(find.textContaining('mail.tm'), findsNothing);
    expect(find.textContaining('http'), findsNothing);
  });

  testWidgets('themes contain only black, white and grey', (tester) async {
    await tester.pumpWidget(app());
    final app0 = tester.widget<MaterialApp>(find.byType(MaterialApp));
    for (final theme in [app0.theme!, app0.darkTheme!]) {
      final c = theme.colorScheme;
      for (final color in [
        c.primary, c.secondary, c.tertiary, c.error, c.surface, c.outline,
        c.primaryContainer, c.secondaryContainer, c.tertiaryContainer,
        c.errorContainer, c.surfaceContainer, c.inversePrimary,
      ]) {
        expect(color.r == color.g && color.g == color.b, isTrue);
      }
    }
    await tester.pumpAndSettle();
  });
}
