import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ghosthub/main.dart';

void main() {
  testWidgets('renders the GHOSTHUB home screen', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: GhosthubApp()),
    );

    expect(find.text('Ghosthub'), findsOneWidget);
    expect(find.text('Welcome to Ghosthub'), findsOneWidget);
  });
}
