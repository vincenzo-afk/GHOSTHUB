import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghosthub/models/account.dart';
import 'package:ghosthub/models/message.dart';
import 'package:ghosthub/providers/account_provider.dart';
import 'package:ghosthub/providers/messages_provider.dart';
import 'package:ghosthub/providers/saved_messages_provider.dart';
import 'package:ghosthub/screens/mailbox_screen.dart';
import 'package:ghosthub/screens/message_detail_screen.dart';
import 'package:ghosthub/screens/saved_messages_screen.dart';
import 'package:ghosthub/services/api_client.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';

import './mailbox_screen_test.mocks.dart';

@GenerateMocks([ApiClient])
void main() {
  late MockApiClient api;
  final account = Account.fromJson({
    'id': 'acc-1',
    'address': 'test@example.com',
  });

  Message message(
    String id,
    String subject, {
    bool seen = false,
    String intro = '',
    String html = '',
    String? from,
    bool hasFiles = false,
  }) => Message.fromJson({
    'id': id,
    'from': {'address': from ?? '$id@example.com', 'name': 'Sender $id'},
    'subject': subject,
    'seen': seen,
    'hasAttachments': hasFiles,
    'intro': intro,
    'html': [if (html.isNotEmpty) html],
    'createdAt': '2023-01-01T12:00:00Z',
  });

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    api = MockApiClient();
    when(api.getMessages()).thenAnswer((_) async => []);
    when(api.markMessageAsSeen(any)).thenAnswer((_) async {});
    when(api.deleteMessage(any)).thenAnswer((_) async {});
  });

  Future<void> pump(
    WidgetTester tester,
    MessagesState state, {
    bool hasAccount = true,
  }) => tester.pumpWidget(
    ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(api),
        accountProvider.overrideWith(
          (ref) =>
              AccountNotifier(api)
                ..state = AccountState(account: hasAccount ? account : null),
        ),
        messagesProvider.overrideWith(
          (ref) => MessagesNotifier(api, ref)..state = state,
        ),
      ],
      child: MaterialApp(home: MailboxScreen(onCreateInbox: () {})),
    ),
  );

  testWidgets('shows a loading indicator during the first load', (
    tester,
  ) async {
    await pump(tester, const MessagesState(isLoading: true));
    expect(find.text('Loading messages...'), findsOneWidget);
  });

  testWidgets('shows the address in an empty inbox', (tester) async {
    await pump(tester, const MessagesState());
    expect(find.text('No messages yet'), findsOneWidget);
    expect(find.textContaining('test@example.com'), findsOneWidget);
  });

  testWidgets('an empty inbox can be pulled to refresh', (tester) async {
    await pump(tester, const MessagesState());
    await tester.drag(find.text('No messages yet'), const Offset(0, 400));
    await tester.pumpAndSettle();
    verify(api.getMessages()).called(1);
  });

  testWidgets('offers to create an address without an inbox', (tester) async {
    await pump(tester, const MessagesState(), hasAccount: false);
    expect(find.text('No active inbox'), findsOneWidget);
    expect(find.text('Create an address'), findsOneWidget);
    expect(find.byIcon(Icons.refresh), findsNothing);
  });

  testWidgets('lists messages with excerpts and copyable codes', (
    tester,
  ) async {
    await pump(
      tester,
      MessagesState(
        messages: [
          message('a', 'Sign in', intro: 'Your code is 482913.'),
          message('b', 'Newsletter', intro: 'Hello', seen: true),
        ],
        lastUpdated: DateTime.now(),
      ),
    );
    expect(find.text('Sender a'), findsOneWidget);
    expect(find.text('Newsletter'), findsOneWidget);
    expect(find.text('Hello'), findsOneWidget);
    expect(find.text('482913'), findsOneWidget);
    expect(find.textContaining('Last updated:'), findsOneWidget);
  });

  testWidgets('filters by search text and unread state', (tester) async {
    await pump(
      tester,
      MessagesState(
        messages: [message('a', 'Invoice'), message('b', 'Hello', seen: true)],
      ),
    );
    await tester.tap(find.text('Unread'));
    await tester.pump();
    expect(find.text('Invoice'), findsOneWidget);
    expect(find.text('Hello'), findsNothing);

    await tester.enterText(find.byType(TextField), 'nothing like this');
    await tester.pump();
    expect(find.text('No matching messages'), findsOneWidget);
  });

  testWidgets('can show the oldest messages first', (tester) async {
    await pump(
      tester,
      MessagesState(messages: [message('a', 'New'), message('b', 'Old')]),
    );
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('New'), lessThan(top('Old')));
    await tester.tap(find.text('Oldest first'));
    await tester.pumpAndSettle();
    expect(top('Old'), lessThan(top('New')));
  });

  testWidgets('long press selects several messages to delete', (tester) async {
    await pump(
      tester,
      MessagesState(
        messages: [
          message('a', 'One'),
          message('b', 'Two'),
          message('c', 'Three'),
        ],
      ),
    );
    await tester.longPress(find.text('One'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Two'));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'T');
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    await tester.tap(find.text('One'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Delete selected'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Three'), findsOneWidget);
    expect(find.text('One'), findsNothing);
    expect(find.text('Inbox'), findsOneWidget);
    verifyNever(api.deleteMessage('c'));
  });

  testWidgets('a saved message stays readable without the mail service', (
    tester,
  ) async {
    when(api.getMessage('a')).thenAnswer(
      (_) async => message('a', 'Keep me', html: '<p>Full body</p>'),
    );
    await pump(tester, MessagesState(messages: [message('a', 'Keep me')]));
    await tester.tap(find.text('Keep me'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Save message'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    clearInteractions(api);

    await tester.tap(find.byTooltip('Saved messages'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep me'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Full body', findRichText: true), findsWidgets);
    verifyNever(api.getMessage(any));

    await tester.tap(find.byTooltip('Remove from saved'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('No saved messages'), findsOneWidget);
  });

  testWidgets('saved messages can be searched, removed and brought back', (
    tester,
  ) async {
    final saved = SavedMessagesNotifier();
    for (final (id, subject) in [('c', 'Three'), ('b', 'Two'), ('a', 'One')]) {
      await saved.save(message(id, subject));
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [savedMessagesProvider.overrideWith((ref) => saved)],
        child: const MaterialApp(home: SavedMessagesScreen()),
      ),
    );
    await tester.enterText(find.byType(TextField), 'two');
    await tester.pumpAndSettle();
    expect(find.text('Two'), findsOneWidget);
    expect(find.text('One'), findsNothing);

    await tester.drag(find.text('Two'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('No matching messages'), findsOneWidget);
    expect(saved.state.map((m) => m.id), ['a', 'c']);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Two'), findsOneWidget);
    expect(saved.state.map((m) => m.id), ['a', 'b', 'c']);
  });

  testWidgets('empties the inbox after confirmation', (tester) async {
    await pump(
      tester,
      MessagesState(messages: [message('a', 'One'), message('b', 'Two')]),
    );
    await tester.tap(find.byTooltip('Delete messages'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Empty inbox'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete all'));
    await tester.pumpAndSettle();
    expect(find.text('No messages yet'), findsOneWidget);
  });

  testWidgets('filters messages that contain a code', (tester) async {
    await pump(
      tester,
      MessagesState(
        messages: [
          message('a', 'Sign in', intro: 'Your code is 482913.'),
          message('b', 'Newsletter'),
        ],
      ),
    );
    await tester.tap(find.text('With code'));
    await tester.pump();
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Newsletter'), findsNothing);
  });

  testWidgets('keeps messages visible below an error', (tester) async {
    await pump(
      tester,
      MessagesState(messages: [message('a', 'Kept')], error: 'Offline'),
    );
    expect(find.text('Offline'), findsOneWidget);
    expect(find.text('Kept'), findsOneWidget);
    await tester.tap(find.text('Dismiss'));
    await tester.pump();
    expect(find.text('Offline'), findsNothing);
  });

  testWidgets('offers a retry when nothing could be loaded', (tester) async {
    await pump(tester, const MessagesState(error: 'Offline'));
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('No messages yet'), findsOneWidget);
  });

  testWidgets('swiping deletes a message after confirmation', (tester) async {
    await pump(tester, MessagesState(messages: [message('a', 'Remove me')]));
    await tester.drag(find.text('Remove me'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Remove me'), findsNothing);
    verify(api.deleteMessage('a')).called(1);
  });

  testWidgets('deletes everything from one sender', (tester) async {
    when(api.getMessage('a')).thenAnswer(
      (_) async => message('a', 'First', from: 'ads@example.com'),
    );
    await pump(
      tester,
      MessagesState(
        messages: [
          message('a', 'First', from: 'ads@example.com'),
          message('b', 'Second', from: 'ads@example.com'),
          message('c', 'Other'),
        ],
      ),
    );
    await tester.tap(find.text('First'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete all from sender'));
    await tester.pumpAndSettle();
    expect(find.text('Delete 2 messages?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    verify(api.deleteMessage('a')).called(1);
    verify(api.deleteMessage('b')).called(1);
    verifyNever(api.deleteMessage('c'));
    expect(find.text('Other'), findsOneWidget);
  });

  testWidgets('opens, marks as read and deletes a message', (tester) async {
    when(api.getMessage('a')).thenAnswer(
      (_) async => message(
        'a',
        'Open me',
        html: '<p>Full body</p><img src="https://tracker.example/x.png">'
            '<a href="https://a.example/c">Confirm your email</a>',
      ),
    );
    await pump(tester, MessagesState(messages: [message('a', 'Open me')]));
    await tester.tap(find.text('Open me'));
    await tester.pumpAndSettle();

    expect(find.byType(MessageDetailScreen), findsOneWidget);
    expect(find.textContaining('Full body', findRichText: true), findsWidgets);
    expect(find.text('Show images'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
    verify(api.markMessageAsSeen('a')).called(1);

    await tester.tap(find.text('Confirm at a.example'));
    await tester.pumpAndSettle();
    expect(find.text('Open a.example?'), findsOneWidget);
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Delete message'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.byType(MessageDetailScreen), findsNothing);
    expect(find.text('No messages yet'), findsOneWidget);
  });

  testWidgets('deletes only read messages, and filters files', (tester) async {
    await pump(
      tester,
      MessagesState(
        messages: [
          message('a', 'First', seen: true),
          message('b', 'Second', hasFiles: true),
        ],
      ),
    );
    await tester.tap(find.text('With files'));
    await tester.pumpAndSettle();
    expect(find.text('First'), findsNothing);
    expect(find.text('Second'), findsOneWidget);
    await tester.tap(find.text('With files'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Delete messages'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete read messages'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    verify(api.deleteMessage('a')).called(1);
    verifyNever(api.deleteMessage('b'));
    expect(find.text('Second'), findsOneWidget);
  });

  testWidgets('saves the selected messages', (tester) async {
    when(api.getMessage('a')).thenAnswer((_) async => message('a', 'First'));
    when(api.getMessage('b')).thenThrow(Exception('offline'));
    await pump(
      tester,
      MessagesState(messages: [message('a', 'First'), message('b', 'Second')]),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MailboxScreen)),
    );
    await tester.longPress(find.text('First'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Save selected'));
    await tester.pumpAndSettle();
    expect(find.text('Saved on this device'), findsOneWidget);
    expect(container.read(savedMessagesProvider).single.id, 'a');

    await tester.longPress(find.text('Second'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Save selected'));
    await tester.pumpAndSettle();
    expect(find.text('Some messages could not be saved.'), findsOneWidget);
    expect(container.read(savedMessagesProvider), hasLength(1));
  });
}
