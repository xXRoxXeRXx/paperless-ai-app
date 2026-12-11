import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/widgets/app_brand.dart';
import 'package:paperless_ai/core/widgets/app_state_view.dart';
import 'package:paperless_ai/features/chat/presentation/saved_chat_row.dart';

import '../../support/app_shell.dart';
import '../../support/fake_chat_history_store.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

/// Starts the app connected, on the same device as every other start with
/// [history], and opens the Archive Chat.
Future<void> _openArchiveChat(
  WidgetTester tester,
  FakeInstance instance,
  FakeChatHistoryStore history,
) async {
  // Ends an app that is already running, so this is a fresh start.
  await tester.pumpWidget(const SizedBox());
  await pumpTestApp(
    tester,
    instance: instance,
    store: FakeCredentialStore(_credentials),
    history: history,
  );
  await openTab(tester, 'Chat');
}

/// Asks [question] and lets the scripted answer [answer] arrive in full.
Future<void> _ask(
  WidgetTester tester,
  FakeInstance instance,
  String question,
  String answer,
) async {
  instance.chatChunks = [FakeSse.delta(answer), FakeSse.done()];
  await tester.enterText(find.byType(TextField), question);
  await tester.testTextInput.receiveAction(TextInputAction.send);
  await tester.pumpAndSettle();
}

Future<void> _openPastChats(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Past chats'));
  await tester.pumpAndSettle();
}

/// Swipes the past chat titled [title] off towards the start.
Future<void> _swipeAway(WidgetTester tester, String title) async {
  await tester.drag(find.text(title), const Offset(-600, 0));
  await tester.pumpAndSettle();
}

void main() {
  late FakeInstance instance;
  late FakeChatHistoryStore history;

  setUp(() {
    instance = FakeInstance()
      ..documents = const [
        FakeDocument(4, title: 'Lease', mimeType: 'image/png'),
      ];
    history = FakeChatHistoryStore();
  });

  testWidgets('past Archive Chats are listed after a restart and can be '
      'continued', (tester) async {
    await _openArchiveChat(tester, instance, history);
    await _ask(tester, instance, 'Water costs?', '40 EUR.');
    await tester.tap(find.byTooltip('New chat'));
    await tester.pumpAndSettle();
    expect(find.text('40 EUR.', findRichText: true), findsNothing);
    await _ask(tester, instance, 'When does the lease end?', 'In 2027.');

    await _openArchiveChat(tester, instance, history);
    expect(find.text('Ask your archive'), findsOneWidget);
    await _openPastChats(tester);
    expect(find.text('When does the lease end?'), findsOneWidget);
    expect(find.text('Water costs?'), findsOneWidget);
    expect(find.textContaining('Archive Chat ·'), findsNWidgets(2));

    await tester.tap(find.text('Water costs?'));
    await tester.pumpAndSettle();
    expect(find.text('Water costs?'), findsOneWidget);
    expect(find.text('40 EUR.', findRichText: true), findsOneWidget);
    await _ask(tester, instance, 'And last year?', '35 EUR.');

    final sent = instance.requests.last.data as Map<Object?, Object?>;
    expect(sent['history'], [
      {'role': 'user', 'content': 'Water costs?'},
      {'role': 'assistant', 'content': '40 EUR.'},
    ]);
  });

  testWidgets('a past Document Chat opens its Document Chat', (tester) async {
    await pumpTestApp(
      tester,
      instance: instance,
      store: FakeCredentialStore(_credentials),
      history: history,
    );
    await tester.tap(find.text('Documents'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lease'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ask about this document'));
    await tester.pumpAndSettle();
    instance.documentChatChunks = [
      FakeSse.delta('Until 2027.'),
      FakeSse.done(),
    ];
    await tester.enterText(find.byType(TextField), 'Until when?');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();

    await _openArchiveChat(tester, instance, history);
    await _openPastChats(tester);
    expect(find.textContaining('Document Chat ·'), findsOneWidget);
    await tester.tap(find.text('Until when?'));
    await tester.pumpAndSettle();

    expect(find.text('Document Chat'), findsOneWidget);
    expect(find.text('Until 2027.', findRichText: true), findsOneWidget);
  });

  testWidgets('past chats open from Overview and from a Document Chat, also '
      'while chat across the archive is switched off', (tester) async {
    instance = FakeInstance(ragEnabled: false)
      ..documents = const [
        FakeDocument(4, title: 'Lease', mimeType: 'image/png'),
      ];
    await pumpTestApp(
      tester,
      instance: instance,
      store: FakeCredentialStore(_credentials),
      history: history,
    );
    await tester.tap(find.text('Documents'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lease'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ask about this document'));
    await tester.pumpAndSettle();
    instance.documentChatChunks = [
      FakeSse.delta('Until 2027.'),
      FakeSse.done(),
    ];
    await tester.enterText(find.byType(TextField), 'Until when?');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();

    await _openPastChats(tester);
    expect(find.text('Until when?'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
    await openTab(tester, 'Overview');

    await openPastChatsFromOverview(tester);
    await _swipeAway(tester, 'Until when?');

    expect(find.text('No past chats'), findsOneWidget);
    expect(history.records, isEmpty);
  });

  testWidgets('a past chat is deleted by swiping it away and comes back '
      'with Undo', (tester) async {
    await _openArchiveChat(tester, instance, history);
    await _ask(tester, instance, 'Water costs?', '40 EUR.');
    await tester.tap(find.byTooltip('New chat'));
    await tester.pumpAndSettle();
    await _ask(tester, instance, 'When does the lease end?', 'In 2027.');
    await _openPastChats(tester);
    expect(find.text('Delete chat'), findsNothing);

    await _swipeAway(tester, 'Water costs?');

    expect(find.text('Water costs?'), findsNothing);
    expect(find.text('When does the lease end?'), findsOneWidget);
    expect(find.text('Chat deleted'), findsOneWidget);
    expect(history.records, hasLength(1));

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(find.text('Water costs?'), findsOneWidget);
    expect(history.records, hasLength(2));
    await tester.tap(find.text('Water costs?'));
    await tester.pumpAndSettle();
    expect(find.text('40 EUR.', findRichText: true), findsOneWidget);
  });

  testWidgets('a past chat is deleted from its action menu and comes back '
      'with Undo', (tester) async {
    await _openArchiveChat(tester, instance, history);
    await _ask(tester, instance, 'Water costs?', '40 EUR.');
    await tester.tap(find.byTooltip('New chat'));
    await tester.pumpAndSettle();
    await _ask(tester, instance, 'When does the lease end?', 'In 2027.');
    await _openPastChats(tester);
    expect(find.byTooltip('Chat actions'), findsNWidgets(2));

    final row = find.ancestor(
      of: find.text('Water costs?'),
      matching: find.byType(SavedChatRow),
    );
    await tester.tap(
      find.descendant(of: row, matching: find.byTooltip('Chat actions')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete chat'));
    await tester.pumpAndSettle();

    expect(find.text('Water costs?'), findsNothing);
    expect(find.text('When does the lease end?'), findsOneWidget);
    expect(find.text('Chat deleted'), findsOneWidget);
    expect(history.records, hasLength(1));

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(find.text('Water costs?'), findsOneWidget);
    expect(history.records, hasLength(2));
  });

  testWidgets('all past chats can be deleted after confirming', (tester) async {
    await _openArchiveChat(tester, instance, history);
    await _ask(tester, instance, 'Water costs?', '40 EUR.');
    await _openPastChats(tester);

    await tester.tap(find.byTooltip('Delete all chats'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Water costs?'), findsOneWidget);

    await tester.tap(find.byTooltip('Delete all chats'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete all'));
    await tester.pumpAndSettle();

    expect(find.text('Water costs?'), findsNothing);
    expect(find.text('No past chats'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AppStateView),
        matching: find.byIcon(Icons.history),
      ),
      findsOneWidget,
      reason: 'the empty history is a whole-area state',
    );
    expect(history.records, isEmpty);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Ask your archive'), findsOneWidget);
    expect(find.byType(AppAiMark), findsOneWidget);
  });
}
