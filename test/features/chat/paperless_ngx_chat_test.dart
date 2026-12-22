import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/shortcuts/app_shortcuts.dart';
import 'package:paperless_ai/features/chat/presentation/archive_chat_screen.dart';
import 'package:paperless_ai/features/chat/presentation/chat_answer_text.dart';
import 'package:paperless_ai/features/chat/presentation/document_chat_screen.dart';
import 'package:paperless_ai/features/documents/presentation/document_detail_screen.dart';

import '../../support/app_shell.dart';
import '../../support/fake_app_shortcuts.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/test_app.dart';

const _standAlone =
    'Each question is answered on its own, without the earlier ones.';

void main() {
  late FakeNgxInstance ngx;

  setUp(
    () => ngx = FakeNgxInstance()
      ..uiSettings = {'ai_enabled': true}
      ..documents = [
        FakeNgxDocument(id: 4, title: 'Lease', mimeType: 'image/png'),
      ],
  );

  Future<void> pump(WidgetTester tester, {FakeAppShortcuts? shortcuts}) =>
      pumpTestApp(
        tester,
        locale: const Locale('en'),
        httpAdapter: ngx,
        shortcuts: shortcuts,
        store: FakeCredentialStore(
          Credentials(
            url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
            apiKey: FakeNgxInstance.validToken,
            instanceType: InstanceType.paperlessNgx,
          ),
        ),
      );

  Future<void> ask(WidgetTester tester, String question) async {
    await tester.enterText(find.byType(TextField), question);
    await tester.testTextInput.receiveAction(TextInputAction.send);
    // The answer ends when its stream closes, which awaits cancellations
    // that complete outside the fake clock.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    }
    await tester.pumpAndSettle();
  }

  testWidgets('Archive Chat answers, and a Source opens its Document', (
    tester,
  ) async {
    final document = ngx.documents.first;
    ngx.chatChunks = [
      'You paid 40 EUR [1].\n\n__PAPERLESS_CHAT_',
      'METADATA__{"references":[{"id":${document.id},"title":"Water bill"}]}',
    ];
    await pump(tester);
    await openTab(tester, 'Chat');
    expect(find.textContaining(_standAlone), findsOneWidget);
    expect(find.byTooltip('Filters'), findsNothing);
    expect(find.byIcon(Icons.tune), findsNothing);

    await ask(tester, 'How much?');

    // The `[1]` of the text is no citation of the first Source.
    expect(find.byType(SourceMarker), findsNothing);
    expect(find.textContaining('METADATA'), findsNothing);
    expect(find.textContaining(_standAlone), findsOneWidget);

    await tester.tap(find.text('Water bill'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<DocumentDetailScreen>(find.byType(DocumentDetailScreen))
          .documentId,
      document.id,
    );
  });

  testWidgets('no content is explained and can be tried again', (tester) async {
    ngx.chatChunks = [
      "Sorry, I couldn't find any content to answer your question.",
    ];
    await pump(tester);
    await openTab(tester, 'Chat');

    await ask(tester, 'How much?');

    expect(find.textContaining('AI index may still be empty'), findsOneWidget);
    expect(find.textContaining('Sorry'), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('the Archive Chat Shortcut opens the chat on a cold start', (
    tester,
  ) async {
    await pump(
      tester,
      shortcuts: FakeAppShortcuts(launchedWith: AppShortcut.archiveChat),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ArchiveChatScreen), findsOneWidget);
  });

  testWidgets('a Document offers Document Chat with AI on', (tester) async {
    await pump(tester);
    await openTab(tester, 'Documents');
    await tester.tap(find.text(ngx.documents.first.title).first);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Ask about this document'));
    await tester.pumpAndSettle();
    expect(find.byType(DocumentChatScreen), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'How much?');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(ngx.chatQuestions.single['document_id'], 4);
  });

  testWidgets('a Document offers no Document Chat with AI off', (tester) async {
    ngx.uiSettings = {};
    await pump(tester);
    await openTab(tester, 'Documents');
    await tester.tap(find.text('Lease').first);
    await tester.pumpAndSettle();

    expect(find.byType(DocumentDetailScreen), findsOneWidget);
    expect(find.byTooltip('Ask about this document'), findsNothing);
  });

  testWidgets('a question of more than 4000 characters is not sent', (
    tester,
  ) async {
    await pump(tester);
    await openTab(tester, 'Chat');
    await ask(tester, 'q' * 4001);
    expect(ngx.chatQuestions, isEmpty);
    expect(find.textContaining('This question is too long'), findsOneWidget);
  });

  testWidgets('with AI off a saved chat can still be read, but nothing '
      'asked', (tester) async {
    ngx.chatChunks = ['You paid 40 EUR.'];
    await pump(tester);
    await openTab(tester, 'Chat');
    await ask(tester, 'How much?');

    // The refusal itself makes the app notice.
    ngx.uiSettings = {};
    await ask(tester, 'And now?');
    expect(
      find.text('Chat is switched off on this Instance.'),
      findsAtLeastNWidgets(1),
    );
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Try again'), findsNothing);
    expect(find.textContaining('You paid 40 EUR.'), findsOneWidget);

    await openTab(tester, 'Overview');
    expect(appShellTab('Chat'), findsNothing);
    await tester.ensureVisible(find.text('How much?'));
    await tester.tap(find.text('How much?'));
    await tester.pumpAndSettle();
    expect(find.byType(ArchiveChatScreen), findsOneWidget);
    expect(find.textContaining('You paid 40 EUR.'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(ArchiveChatScreen), findsNothing);
    expect(overviewScreen, findsOneWidget);
  });
}
