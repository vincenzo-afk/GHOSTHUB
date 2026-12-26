import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghosthub/providers/lock_provider.dart';
import 'package:ghosthub/screens/lock_screen.dart';

void main() {
  Future<void> type(WidgetTester tester, String pin) async {
    for (final digit in pin.split('')) {
      await tester.tap(find.widgetWithText(OutlinedButton, digit));
      await tester.pump();
    }
    await tester.tap(find.byIcon(Icons.check));
    await tester.pumpAndSettle();
  }

  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          builder: (_, child) => LockGate(child: child!),
          home: Builder(
            builder: (context) => Scaffold(
              body: Column(
                children: [
                  TextButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => const AlertDialog(title: Text('Secret')),
                    ),
                    child: const Text('Open'),
                  ),
                  Consumer(
                    builder: (context, ref, _) => TextButton(
                      onPressed: () async {
                        final pin = await Navigator.of(context).push(
                          MaterialPageRoute<String>(
                            builder: (_) => const NewPinScreen(),
                          ),
                        );
                        await ref.read(lockProvider.notifier).setPin(pin);
                      },
                      child: const Text('Set'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('is out of the way without a PIN', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    await start(tester);
    expect(find.byType(PinPad), findsNothing);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Secret'), findsOneWidget);
  });

  testWidgets('opens only with the right PIN and slows down guessing', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({'app_pin': '2580'});
    await start(tester);
    expect(find.text('Enter your PIN'), findsOneWidget);
    await tester.tap(find.text('Open'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Secret'), findsNothing);

    for (var i = 0; i < 4; i++) {
      await type(tester, '1111');
      expect(find.text('Wrong PIN'), findsOneWidget);
    }
    await type(tester, '1111');
    expect(find.textContaining('Too many attempts'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, '2'));
    await tester.pump();
    expect(find.text('●'), findsNothing);

    await tester.pump(const Duration(seconds: 31));
    await type(tester, '2580');
    expect(find.byType(PinPad), findsNothing);
  });

  testWidgets('covers an open dialog after a longer absence', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'app_pin': '2580'});
    await start(tester);
    await type(tester, '2580');
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final notifier = ProviderScope.containerOf(
      tester.element(find.byType(LockGate)),
    ).read(lockProvider.notifier);
    final now = DateTime(2026);
    notifier
      ..onHide(now: now)
      ..onShow(now: now.add(const Duration(seconds: 20)));
    await tester.pump();
    expect(find.byType(PinPad), findsNothing);

    notifier
      ..onHide(now: now)
      ..onShow(now: now.add(const Duration(minutes: 2)));
    await tester.pump();
    expect(find.byType(PinPad), findsOneWidget);
    await type(tester, '2580');
    expect(find.text('Secret'), findsOneWidget);
  });

  testWidgets('a new PIN has to be entered twice', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    await start(tester);
    await tester.tap(find.text('Set'));
    await tester.pumpAndSettle();
    await type(tester, '1234');
    expect(find.text('Enter it again'), findsOneWidget);
    await type(tester, '9999');
    expect(find.text('The PINs are different'), findsOneWidget);
    await type(tester, '1234');
    expect(find.text('Open'), findsOneWidget);
    expect(
      await const FlutterSecureStorage().read(key: 'app_pin'),
      '1234',
    );
  });
}
