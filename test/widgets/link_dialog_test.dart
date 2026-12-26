import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghosthub/widgets/ui_helpers.dart';

void main() {
  testWidgets('removes tracking from a link unless it is turned off', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    const clean = 'https://a.example/?id=1';
    const original = 'https://a.example/?id=1&utm_source=mail';
    const warning =
        'The message shows bank.com, but this link opens a.example.';
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => openLink(context, original, label: 'bank.com'),
            child: const Text('Link'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Link'));
    await tester.pumpAndSettle();
    expect(find.text(clean), findsOneWidget);
    expect(find.text(warning), findsOneWidget);
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(copied, clean);

    await tester.tap(find.text('Link'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text(original), findsOneWidget);
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(copied, original);
  });
}
