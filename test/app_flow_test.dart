import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghosthub/main.dart';
import 'package:ghosthub/models/account.dart';
import 'package:ghosthub/models/free_number.dart';
import 'package:ghosthub/models/mail_session.dart';
import 'package:ghosthub/models/message.dart';
import 'package:ghosthub/providers/account_provider.dart';
import 'package:ghosthub/providers/free_number_provider.dart';
import 'package:ghosthub/providers/update_provider.dart';
import 'package:ghosthub/services/update_service.dart';
import 'package:ghosthub/services/window_service.dart';
import 'package:ghosthub/widgets/ui_helpers.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mockito/mockito.dart';

import 'providers/messages_provider_test.mocks.dart';

void main() {
  late MockApiClient api;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    api = MockApiClient();
    when(api.createInbox()).thenAnswer(
      (_) async => MailSession(
        provider: MailProvider.fallback,
        account: Account.fromJson({'id': 'a', 'address': 'a@example.com'}),
      ),
    );
    when(api.getMessages()).thenAnswer(
      (_) async => [
        Message.fromJson({
          'id': '1',
          'from': {'address': 'hi@acme.com', 'name': 'Acme'},
          'subject': 'Hello',
          'createdAt': '2023-01-01T12:00:00Z',
        }),
      ],
    );
  });

  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiClientProvider.overrideWithValue(api),
          appVersionProvider.overrideWith((ref) => '1.0.0'),
          updateServiceProvider.overrideWithValue(
            UpdateService(
              httpClient: MockClient(
                (_) async => http.Response('{"tag_name":"v1.0.0"}', 200),
              ),
            ),
          ),
        ],
        child: const GhosthubApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  int tab(WidgetTester tester) =>
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

  testWidgets('makes up sign-up details for the open inbox', (tester) async {
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await start(tester);
    await tester.tap(find.text('Generate Email'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Sign-up details'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Sign-up details'));
    await tester.pumpAndSettle();
    expect(find.text('a@example.com'), findsOneWidget);
    expect(find.text('Date of birth'), findsOneWidget);

    String password() => (tester
            .widget<ListTile>(find.widgetWithText(ListTile, 'Password'))
            .subtitle! as Text)
        .data!;
    expect(password(), hasLength(16));
    await tester.tap(find.text('Symbols in the password'));
    await tester.pumpAndSettle();
    expect(password(), matches(r'^[a-zA-Z0-9]{16}$'));
  });

  testWidgets('offers the newest code next to the address', (tester) async {
    Message mail(String id, String code, Duration age) => Message.fromJson({
          'id': id,
          'from': {'address': 'hi@acme.com', 'name': 'Acme'},
          'subject': 'Your code is $code',
          'createdAt': DateTime.now().subtract(age).toIso8601String(),
        });
    when(api.getMessages()).thenAnswer(
      (_) async => [
        mail('1', '111111', const Duration(minutes: 9)),
        mail('2', '222222', const Duration(minutes: 2)),
        mail('3', '333333', const Duration(hours: 2)),
      ],
    );
    await start(tester);
    await tester.tap(find.text('Generate Email'));
    await tester.pumpAndSettle();
    expect(find.text('Code from Acme'), findsOneWidget);
    expect(find.widgetWithText(CodeButton, '222222'), findsOneWidget);
  });

  testWidgets('opens on the chosen tab', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'start_tab': '2'});
    await start(tester);
    expect(tab(tester), 2);
  });

  testWidgets('counts new SMS until the phone tab is opened', (tester) async {
    await start(tester);
    final notifier = ProviderScope.containerOf(
      tester.element(find.byType(NavigationBar)),
    ).read(freeNumberProvider.notifier);
    final number = FreeNumber(
      country: 45,
      number: '111',
      fullNumber: '+45111',
      sinceId: 1,
      takenAt: DateTime.now(),
    );
    const sms = FreeSms(id: 2, sender: 'Acme', text: 'Hello');
    notifier.state = FreeNumberState(numbers: [number]);
    await tester.pump();
    notifier.state = FreeNumberState(numbers: [number.copyWith(messages: [sms])]);
    await tester.pumpAndSettle();
    Finder count() => find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('1'),
        );
    final before = count().evaluate().length;
    await tester.tap(find.text('Phone'));
    await tester.pumpAndSettle();
    expect(before - count().evaluate().length, 1);
  });

  testWidgets('hides the window when the setting is on', (tester) async {
    final calls = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      WindowService.channel,
      (call) async => calls.add(call.arguments),
    );
    FlutterSecureStorage.setMockInitialValues({'hide_screen': 'true'});
    await start(tester);
    expect(calls, [true]);
  });

  testWidgets('lists codes from mail and SMS, newest first', (tester) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    when(api.getMessages()).thenAnswer(
      (_) async => [
        Message.fromJson({
          'id': '1',
          'from': {'address': 'hi@acme.com', 'name': 'Acme'},
          'subject': 'Your code is 482913',
          'createdAt': '2023-01-01T12:00:00Z',
        }),
      ],
    );
    await start(tester);
    await tester.tap(find.text('Generate Email'));
    await tester.pumpAndSettle();
    ProviderScope.containerOf(tester.element(find.byType(NavigationBar)))
        .read(freeNumberProvider.notifier)
        .state = FreeNumberState(
      numbers: [
        FreeNumber(
          country: 45,
          number: '111',
          fullNumber: '+45111',
          sinceId: 1,
          takenAt: DateTime.now(),
          messages: [
            FreeSms(
              id: 2,
              sender: 'Shop',
              text: 'Code 7391',
              code: '7391',
              createdAt: DateTime.now(),
            ),
          ],
        ),
      ],
    );
    await tester.tap(find.text('My codes'));
    await tester.pumpAndSettle();
    expect(find.text('Shop to +45111'), findsOneWidget);
    expect(find.text('Acme'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('7391')).dy,
      lessThan(tester.getTopLeft(find.text('482913')).dy),
    );
  });

  testWidgets('deletes another inbox without opening it', (tester) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await start(tester);
    await tester.tap(find.text('Generate Email'));
    await tester.pumpAndSettle();
    when(api.createInbox()).thenAnswer(
      (_) async => MailSession(
        provider: MailProvider.fallback,
        account: Account.fromJson({'id': 'b', 'address': 'b@example.com'}),
      ),
    );
    await tester.tap(find.text('New random address'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Options for a@example.com'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete inbox'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('a@example.com'), findsNothing);
    expect(find.text('b@example.com'), findsOneWidget);
    final deleted =
        verify(api.deleteInbox(captureAny)).captured.single as MailSession;
    expect(deleted.id, 'a');
  });

  testWidgets('copies a code when it arrives, if wanted', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'auto_copy_codes': 'true'});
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
    await start(tester);
    await tester.tap(find.text('Generate Email'));
    await tester.pumpAndSettle();
    expect(copied, isNull);
    when(api.getMessages()).thenAnswer(
      (_) async => [
        Message.fromJson({
          'id': '2',
          'from': {'address': 'hi@acme.com'},
          'subject': 'Your code is 482913',
          'createdAt': DateTime.now().toIso8601String(),
        }),
      ],
    );
    await tester.pump(const Duration(seconds: 16));
    await tester.pump();
    expect(copied, '482913');
    expect(find.text('Code 482913 copied'), findsOneWidget);
  });

  testWidgets('asks before it turns on deleting old inboxes', (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await start(tester);
    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Never'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('After 7 days').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('older than 7 days'), findsOneWidget);
    await tester.tap(find.text('Turn on'));
    await tester.pumpAndSettle();
    expect(find.text('After 7 days'), findsOneWidget);
  });

  testWidgets('back ends a selection before it leaves the inbox', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.text('Generate Email'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Inbox'));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Hello'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsNothing);
    expect(tab(tester), 1);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tab(tester), 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('new mail in another inbox is counted and announced', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.text('Generate Email'));
    await tester.pumpAndSettle();

    var unread = 1;
    when(api.getRecentMessages(any)).thenAnswer(
      (_) async => [
        for (var i = 0; i < unread; i++) Message.fromJson({'id': '$i'}),
      ],
    );
    when(api.createInbox()).thenAnswer(
      (_) async => MailSession(
        provider: MailProvider.fallback,
        account: Account.fromJson({'id': 'b', 'address': 'b@example.com'}),
      ),
    );
    final create = find.text('New random address');
    await tester.scrollUntilVisible(
      create,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(create);
    await tester.pumpAndSettle();
    expect(find.text('1 new'), findsOneWidget);
    expect(find.text('New mail in a@example.com'), findsNothing);

    unread = 2;
    await tester.pump(const Duration(seconds: 61));
    await tester.pumpAndSettle();
    expect(find.text('2 new'), findsOneWidget);
    expect(find.text('New mail in a@example.com'), findsOneWidget);

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(tab(tester), 1);
    verify(
      api.useSession(argThat(predicate<MailSession?>((s) => s?.id == 'a'))),
    ).called(2);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a Gmail address needs a key and is only checked on request', (
    tester,
  ) async {
    when(api.createGmailInbox(any)).thenAnswer(
      (_) async => MailSession(
        provider: MailProvider.gmail,
        account: Account.fromJson({'id': 'g', 'address': 'j.doe@gmail.com'}),
      ),
    );
    await start(tester);
    await tester.tap(find.text('Gmail generator'));
    await tester.pumpAndSettle();
    expect(find.text('Create address'), findsNothing);

    await tester.tap(find.text('Add your API key'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      ' my-key ',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(
      await const FlutterSecureStorage().read(key: 'gmail_api_key'),
      'my-key',
    );

    await tester.tap(find.text('Create address'));
    await tester.pumpAndSettle();
    expect(find.text('j.doe@gmail.com'), findsOneWidget);
    verify(api.getMessages()).called(1);
    await tester.pump(const Duration(minutes: 5));
    verifyNever(api.getMessages());

    await tester.tap(find.text('Inbox'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();
    verify(api.getMessages()).called(1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('shows variations of the own Gmail address', (tester) async {
    await start(tester);
    await tester.tap(find.text('Gmail generator'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'jdoe@gmail.com');
    await tester.pumpAndSettle();
    await tester.tap(find.text('name+tag@'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show variations'));
    await tester.pumpAndSettle();
    expect(find.textContaining('jdoe+'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a copied backup can be restored from the settings', (
    tester,
  ) async {
    String? clipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await start(tester);
    await tester.tap(find.text('Generate Email'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    final settings = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(
      find.text('Copy backup'),
      200,
      scrollable: settings,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy backup'));
    await tester.pumpAndSettle();
    expect(find.textContaining('contains the passwords'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Copy'));
    await tester.pumpAndSettle();
    expect(clipboard, contains('a@example.com'));

    Future<void> restore(String text) async {
      ScaffoldMessenger.of(
        tester.element(find.byType(NavigationBar)),
      ).clearSnackBars();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Restore'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        text,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Restore'));
      await tester.pumpAndSettle();
    }

    await restore('nonsense');
    expect(find.text('This is not a Ghosthub backup.'), findsOneWidget);
    await restore(clipboard!.replaceAll('a@example', 'b@example'));
    expect(find.text('You already have these inboxes.'), findsOneWidget);
    await restore(clipboard!.replaceAll('"a"', '"b"'));
    expect(find.text('1 inbox restored'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
