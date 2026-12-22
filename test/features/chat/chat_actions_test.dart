import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/features/chat/data/chat_event.dart';
import 'package:paperless_ai/features/chat/presentation/chat_message_actions.dart';
import 'package:paperless_ai/l10n/generated/app_localizations.dart';

import '../../support/archive_chat.dart';
import '../../support/fake_chat_history_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_share_service.dart';

/// Asks [question] and lets the scripted answer arrive in full.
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

/// Records what the app puts on the system clipboard.
List<String> _recordClipboard(WidgetTester tester) {
  final copied = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return copied;
}

void main() {
  testWidgets('a completed answer can be copied', (tester) async {
    final copied = _recordClipboard(tester);
    final instance = FakeInstance();
    await openArchiveChat(tester, instance);
    await _ask(tester, instance, 'Water costs?', 'You paid 40 EUR.');

    await tester.tap(find.byTooltip('Copy answer'));
    await tester.pumpAndSettle();

    expect(copied, ['You paid 40 EUR.']);
    expect(find.text('Answer copied'), findsOneWidget);
  });

  testWidgets('an answer in Markdown is copied and shared as plain text', (
    tester,
  ) async {
    final copied = _recordClipboard(tester);
    final share = FakeShareService();
    final instance = FakeInstance();
    await openArchiveChat(tester, instance, share: share);
    await _ask(
      tester,
      instance,
      'Which bills are open?',
      '**Two** bills are open:\n\n'
          '| Bill | Amount |\n| --- | --- |\n'
          '| Water | 40 EUR |\n| Power | *60 EUR* |',
    );

    await tester.tap(find.byTooltip('Copy answer'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Share answer'));
    await tester.pumpAndSettle();

    const expected =
        'Two bills are open:\n\n'
        'Bill: Water · Amount: 40 EUR\n'
        'Bill: Power · Amount: 60 EUR';
    expect(copied, [expected]);
    expect(share.sharedTexts, [expected]);
  });

  testWidgets('a question can be copied with a long press', (tester) async {
    final copied = _recordClipboard(tester);
    final instance = FakeInstance();
    await openArchiveChat(tester, instance);
    await _ask(tester, instance, 'Water costs?', 'You paid 40 EUR.');

    await tester.longPress(find.text('Water costs?'));
    await tester.pumpAndSettle();

    expect(copied, ['Water costs?']);
    expect(find.text('Question copied'), findsOneWidget);
  });

  testWidgets('the actions and confirmations are in German', (tester) async {
    _recordClipboard(tester);
    final instance = FakeInstance();
    await openArchiveChat(tester, instance, locale: const Locale('de'));
    await _ask(tester, instance, 'Wasserkosten?', '40 EUR.');

    expect(find.byTooltip('Antwort teilen'), findsOneWidget);
    expect(find.byTooltip('Antwort neu erzeugen'), findsOneWidget);
    await tester.tap(find.byTooltip('Antwort kopieren'));
    await tester.pumpAndSettle();
    expect(find.text('Antwort kopiert'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();

    await tester.longPress(find.text('Wasserkosten?'));
    await tester.pumpAndSettle();
    expect(find.text('Frage kopiert'), findsOneWidget);
  });

  testWidgets('a stopped answer can be shared as text', (tester) async {
    final share = FakeShareService();
    final stream = StreamController<String>();
    final instance = FakeInstance()..chatStream = stream;
    await openArchiveChat(tester, instance, share: share);
    await sendChatQuestion(tester, 'Tell me everything');
    stream.add(FakeSse.delta('Once upon'));
    await letAnswerArrive(tester);
    expect(find.byTooltip('Share answer'), findsNothing);

    await tester.tap(find.byTooltip('Stop answer'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Share answer'));
    await tester.pumpAndSettle();

    expect(share.sharedTexts, ['Once upon']);
  });

  testWidgets('an answer stopped before any text offers neither copy nor '
      'share, only regenerate', (tester) async {
    final stream = StreamController<String>();
    final instance = FakeInstance()..chatStream = stream;
    await openArchiveChat(tester, instance);
    await sendChatQuestion(tester, 'Tell me everything');

    await tester.tap(find.byTooltip('Stop answer'));
    await tester.pumpAndSettle();

    expect(find.text('Stopped'), findsOneWidget);
    expect(find.byTooltip('Copy answer'), findsNothing);
    expect(find.byTooltip('Share answer'), findsNothing);
    expect(find.byTooltip('Regenerate answer'), findsOneWidget);
  });

  testWidgets('regenerating the latest answer asks again with the earlier '
      'turns and replaces it, also in the history on the device', (
    tester,
  ) async {
    final instance = FakeInstance();
    final history = FakeChatHistoryStore();
    await openArchiveChat(tester, instance, history: history);
    await _ask(tester, instance, 'Water costs?', '40 EUR.');
    await _ask(tester, instance, 'And last year?', '30 EUR.');
    // Only the latest answer can be regenerated.
    expect(find.byTooltip('Regenerate answer'), findsOneWidget);

    instance.chatChunks = [FakeSse.delta('35 EUR.'), FakeSse.done()];
    await tester.tap(find.byTooltip('Regenerate answer'));
    await tester.pumpAndSettle();

    final sent = instance.requests.last.data as Map<Object?, Object?>;
    expect(sent['question'], 'And last year?');
    expect(sent['history'], [
      {'role': 'user', 'content': 'Water costs?'},
      {'role': 'assistant', 'content': '40 EUR.'},
    ]);
    expect(find.text('And last year?'), findsOneWidget);
    expect(find.text('30 EUR.', findRichText: true), findsNothing);
    expect(find.text('35 EUR.', findRichText: true), findsOneWidget);

    // After a restart the past chat holds the new answer only.
    await reopenPastArchiveChat(tester, instance, history, 'Water costs?');
    expect(find.text('And last year?'), findsOneWidget);
    expect(find.text('30 EUR.', findRichText: true), findsNothing);
    expect(find.text('35 EUR.', findRichText: true), findsOneWidget);
  });

  testWidgets('regenerating a stopped answer asks again without it and '
      'replaces it, also in the history on the device', (tester) async {
    final instance = FakeInstance();
    final history = FakeChatHistoryStore();
    await openArchiveChat(tester, instance, history: history);
    await _ask(tester, instance, 'Water costs?', '40 EUR.');

    final stream = StreamController<String>();
    instance.chatStream = stream;
    await sendChatQuestion(tester, 'And last year?');
    stream.add(FakeSse.delta('Last year you'));
    await letAnswerArrive(tester);
    await tester.tap(find.byTooltip('Stop answer'));
    await tester.pumpAndSettle();

    instance
      ..chatStream = null
      ..chatChunks = [FakeSse.delta('30 EUR.'), FakeSse.done()];
    await tester.tap(find.byTooltip('Regenerate answer'));
    await tester.pumpAndSettle();

    final sent = instance.requests.last.data as Map<Object?, Object?>;
    expect(sent['question'], 'And last year?');
    expect(sent['history'], [
      {'role': 'user', 'content': 'Water costs?'},
      {'role': 'assistant', 'content': '40 EUR.'},
    ]);
    expect(find.text('Last year you', findRichText: true), findsNothing);
    expect(find.text('Stopped'), findsNothing);
    expect(find.text('30 EUR.', findRichText: true), findsOneWidget);

    await reopenPastArchiveChat(tester, instance, history, 'Water costs?');
    expect(find.text('And last year?'), findsOneWidget);
    expect(find.text('Last year you', findRichText: true), findsNothing);
    expect(find.text('30 EUR.', findRichText: true), findsOneWidget);
  });

  testWidgets('trying a failed answer again asks again without it and '
      'replaces it, also in the history on the device', (tester) async {
    final instance = FakeInstance();
    final history = FakeChatHistoryStore();
    await openArchiveChat(tester, instance, history: history);
    await _ask(tester, instance, 'Water costs?', '40 EUR.');
    instance.chatChunks = [FakeSse.error('Provider overloaded')];
    await tester.enterText(find.byType(TextField), 'And last year?');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(
      find.text('The Instance could not answer: Provider overloaded'),
      findsOneWidget,
    );

    instance.chatChunks = [FakeSse.delta('30 EUR.'), FakeSse.done()];
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    final sent = instance.requests.last.data as Map<Object?, Object?>;
    expect(sent['question'], 'And last year?');
    expect(sent['history'], [
      {'role': 'user', 'content': 'Water costs?'},
      {'role': 'assistant', 'content': '40 EUR.'},
    ]);
    expect(find.textContaining('could not answer'), findsNothing);
    expect(find.text('30 EUR.', findRichText: true), findsOneWidget);

    await reopenPastArchiveChat(tester, instance, history, 'Water costs?');
    expect(find.text('And last year?'), findsOneWidget);
    expect(find.textContaining('could not answer'), findsNothing);
    expect(find.text('30 EUR.', findRichText: true), findsOneWidget);
  });

  testWidgets(
    'a failed regenerate of the first answer keeps the previous answer in '
    'device history',
    (tester) async {
      final instance = FakeInstance();
      final history = FakeChatHistoryStore();
      await openArchiveChat(tester, instance, history: history);
      await _ask(tester, instance, 'Water costs?', '40 EUR.');

      instance.chatChunks = [FakeSse.error('Provider overloaded')];
      await tester.tap(find.byTooltip('Regenerate answer'));
      await tester.pumpAndSettle();
      expect(
        find.text('The Instance could not answer: Provider overloaded'),
        findsOneWidget,
      );

      await reopenPastArchiveChat(tester, instance, history, 'Water costs?');
      expect(find.text('Water costs?'), findsOneWidget);
      expect(find.text('40 EUR.', findRichText: true), findsOneWidget);
    },
  );

  testWidgets('a stopped answer keeps its text and Stopped when its chat is '
      'reopened after a restart', (tester) async {
    final instance = FakeInstance();
    final history = FakeChatHistoryStore();
    final stream = StreamController<String>();
    instance.chatStream = stream;
    await openArchiveChat(tester, instance, history: history);
    await sendChatQuestion(tester, 'Which bills are open?');
    stream.add(FakeSse.delta('The **water bill** is'));
    await letAnswerArrive(tester);
    await tester.tap(find.byTooltip('Stop answer'));
    await tester.pumpAndSettle();

    await reopenPastArchiveChat(
      tester,
      instance,
      history,
      'Which bills are open?',
    );
    expect(find.text('The water bill is', findRichText: true), findsOneWidget);
    expect(find.text('Stopped'), findsOneWidget);
  });

  testWidgets('a stopped answer keeps its text and Stopped when its chat is '
      'opened again from Past chats', (tester) async {
    final instance = FakeInstance();
    final history = FakeChatHistoryStore();
    final stream = StreamController<String>();
    instance.chatStream = stream;
    await openArchiveChat(tester, instance, history: history);
    await sendChatQuestion(tester, 'Which bills are open?');
    stream.add(FakeSse.delta('The **water bill** is'));
    await letAnswerArrive(tester);
    await tester.tap(find.byTooltip('Stop answer'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Past chats'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Which bills are open?'));
    await tester.pumpAndSettle();
    expect(find.text('The water bill is', findRichText: true), findsOneWidget);
    expect(find.text('Stopped'), findsOneWidget);
  });

  testWidgets(
    'a failed regenerate of a later answer keeps the previous answer in '
    'device history',
    (tester) async {
      final instance = FakeInstance();
      final history = FakeChatHistoryStore();
      await openArchiveChat(tester, instance, history: history);
      await _ask(tester, instance, 'Water costs?', '40 EUR.');
      await _ask(tester, instance, 'And last year?', '30 EUR.');

      instance.chatChunks = [FakeSse.error('Provider overloaded')];
      await tester.tap(find.byTooltip('Regenerate answer'));
      await tester.pumpAndSettle();
      expect(
        find.text('The Instance could not answer: Provider overloaded'),
        findsOneWidget,
      );

      await reopenPastArchiveChat(tester, instance, history, 'Water costs?');
      expect(find.text('Water costs?'), findsOneWidget);
      expect(find.text('40 EUR.', findRichText: true), findsOneWidget);
      expect(find.text('And last year?'), findsOneWidget);
      expect(find.text('30 EUR.', findRichText: true), findsOneWidget);
    },
  );

  testWidgets(
    'stopping a regenerate before any text arrives keeps the previous answer '
    'in device history',
    (tester) async {
      final instance = FakeInstance();
      final history = FakeChatHistoryStore();
      await openArchiveChat(tester, instance, history: history);
      await _ask(tester, instance, 'Water costs?', '40 EUR.');
      await _ask(tester, instance, 'And last year?', '30 EUR.');

      final stream = StreamController<String>();
      instance.chatStream = stream;
      await tester.tap(find.byTooltip('Regenerate answer'));
      await letAnswerArrive(tester);
      await tester.tap(find.byTooltip('Stop answer'));
      await tester.pumpAndSettle();

      await reopenPastArchiveChat(tester, instance, history, 'Water costs?');
      expect(find.text('And last year?'), findsOneWidget);
      expect(find.text('30 EUR.', findRichText: true), findsOneWidget);
    },
  );

  testWidgets(
    'copying and sharing an answer with Sources keeps [n] markers and appends '
    'a Sources footnote list',
    (tester) async {
      final copied = _recordClipboard(tester);
      final share = FakeShareService();
      final instance = FakeInstance()
        ..chatChunks = [
          FakeSse.sources(const [
            FakeSemanticSource(
              8,
              title: 'Water bill',
              score: 0.9,
              correspondent: 'City Water',
              created: '2026-03-14',
              snippet: '40 EUR',
            ),
            FakeSemanticSource(
              9,
              title: 'Power bill',
              score: 0.8,
              created: null,
              snippet: '60 EUR',
            ),
          ]),
          FakeSse.delta('You paid 40 EUR [1] and 60 EUR [2].'),
          FakeSse.done(),
        ];
      await openArchiveChat(tester, instance, share: share);
      await sendChatQuestion(tester, 'What did I pay?');
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Copy answer'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Share answer'));
      await tester.pumpAndSettle();

      const expected =
          'You paid 40 EUR [1] and 60 EUR [2].\n\n'
          'Sources:\n'
          '[1] Water bill · City Water · Mar 14, 2026\n'
          '[2] Power bill';
      expect(copied, [expected]);
      expect(share.sharedTexts, [expected]);
    },
  );

  testWidgets('Sources the text does not cite by number are listed without '
      'one', (tester) async {
    late String text;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) {
            text = formatChatAnswerForExport(context, 'Paid [1].', const [
              ChatSource(
                number: 1,
                documentId: 8,
                title: 'Water bill',
                citedInText: false,
              ),
            ]);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(text, 'Paid [1].\n\nSources:\n• Water bill');
  });
}
