import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/archive_chat.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';
import '../../support/app_shell.dart';

/// Lets the end of a response stream arrive. dio delivers it outside the
/// fake test clock, so it needs a moment of real time.
Future<void> _letStreamClose(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

const _waterBill = FakeSemanticSource(
  8,
  title: 'Water bill',
  score: 0.81,
  correspondent: 'City Water',
  created: '2026-03-14',
  snippet: 'Annual water <mark>consumption</mark> 40 EUR',
);

/// The failure [text] sits in a compact row with an error icon in the
/// error colour and a Try again action, not in a card.
void _expectInlineFailure(WidgetTester tester, Finder text) {
  expect(text, findsOneWidget);
  final row = find.ancestor(of: text, matching: find.byType(Row)).first;
  final icon = find.descendant(
    of: row,
    matching: find.byIcon(Icons.error_outline),
  );
  expect(icon, findsOneWidget);
  expect(
    tester.widget<Icon>(icon).color,
    Theme.of(tester.element(text)).colorScheme.error,
  );
  expect(
    find.descendant(of: row, matching: find.text('Try again')),
    findsOneWidget,
  );
  expect(find.ancestor(of: text, matching: find.byType(Card)), findsNothing);
}

void main() {
  testWidgets('hides the Archive Chat title, paints a semi-transparent status '
      'bar scrim and keeps the top-right action icons sticky while scrolling', (
    tester,
  ) async {
    tester.view.padding = const FakeViewPadding(top: 24);
    addTearDown(tester.view.resetPadding);
    final longAnswer = List.generate(
      30,
      (i) => 'Line ${i + 1} of the answer.',
    ).join('\n\n');
    final instance = FakeInstance()
      ..chatChunks = [FakeSse.delta(longAnswer), FakeSse.done()];
    await openArchiveChat(tester, instance);

    expect(find.text('Archive Chat'), findsNothing);
    final scrimFinder = find.byKey(const Key('chat-status-bar-scrim'));
    expect(scrimFinder, findsOneWidget);
    final scrimColor = tester.widget<ColoredBox>(scrimFinder).color;
    expect(scrimColor.a, greaterThan(0));
    expect(scrimColor.a, lessThan(1));

    await sendChatQuestion(tester, 'Long question?');
    await tester.pumpAndSettle();

    final filterTopBefore = tester.getTopLeft(find.byTooltip('Filters')).dy;
    final historyTopBefore = tester.getTopLeft(find.byIcon(Icons.history)).dy;

    await tester.drag(find.byType(ListView).first, const Offset(0, 300));
    await tester.pumpAndSettle();

    expect(
      tester.getTopLeft(find.byTooltip('Filters')).dy,
      closeTo(filterTopBefore, 0.5),
    );
    expect(
      tester.getTopLeft(find.byIcon(Icons.history)).dy,
      closeTo(historyTopBefore, 0.5),
    );

    // The sticky actions sit on an opaque pill: no message shows through.
    final actionsPill = tester
        .widgetList<Material>(
          find.ancestor(
            of: find.byTooltip('Filters'),
            matching: find.byType(Material),
          ),
        )
        .firstWhere((material) => material.borderRadius != null);
    expect(actionsPill.color?.a, 1);
  });

  testWidgets('the answer streams in, with a progress line until text starts', (
    tester,
  ) async {
    final stream = StreamController<String>();
    final instance = FakeInstance()..chatStream = stream;
    await openArchiveChat(tester, instance);

    await sendChatQuestion(tester, 'What did I pay for water?');
    expect(find.text('What did I pay for water?'), findsOneWidget);

    stream.add(FakeSse.status('Searching documents…'));
    await letAnswerArrive(tester);
    expect(find.text('Searching documents…'), findsOneWidget);

    stream.add(FakeSse.delta('You paid '));
    await letAnswerArrive(tester);
    expect(find.text('Searching documents…'), findsNothing);
    expect(find.text('You paid', findRichText: true), findsOneWidget);

    stream.add(FakeSse.delta('40 EUR.'));
    await letAnswerArrive(tester);
    expect(find.text('You paid 40 EUR.', findRichText: true), findsOneWidget);

    stream
      ..add(FakeSse.done())
      ..close();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Stop answer'), findsNothing);
    expect(find.byTooltip('Send'), findsOneWidget);
  });

  testWidgets('New chat appears once the conversation has started and '
      'goes again when it starts a new one', (tester) async {
    final instance = FakeInstance()
      ..chatChunks = [FakeSse.delta('Yes.'), FakeSse.done()];
    await openArchiveChat(tester, instance);
    expect(find.byTooltip('New chat'), findsNothing);

    await sendChatQuestion(tester, 'Is it paid?');
    await tester.pumpAndSettle();
    expect(find.byTooltip('New chat'), findsOneWidget);

    await tester.tap(find.byTooltip('New chat'));
    await tester.pumpAndSettle();
    expect(find.text('Is it paid?'), findsNothing);
    expect(find.byTooltip('New chat'), findsNothing);
  });

  testWidgets('the stop button ends the answer and keeps its text', (
    tester,
  ) async {
    final stream = StreamController<String>();
    final instance = FakeInstance()..chatStream = stream;
    await openArchiveChat(tester, instance);
    await sendChatQuestion(tester, 'Tell me everything');
    stream.add(FakeSse.delta('Once upon'));
    await letAnswerArrive(tester);

    await tester.tap(find.byTooltip('Stop answer'));
    await tester.pumpAndSettle();

    expect(instance.chatCancellations, 1);
    expect(find.text('Once upon', findRichText: true), findsOneWidget);
    expect(find.text('Stopped'), findsOneWidget);
    expect(find.byTooltip('Send'), findsOneWidget);
  });

  testWidgets('Sources are listed under the answer and markers name them', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..chatChunks = [
        FakeSse.status('Searching documents…'),
        FakeSse.sources(const [_waterBill]),
        FakeSse.delta('You paid 40 EUR [1]. See also [7].'),
        FakeSse.done(),
      ];
    await openArchiveChat(tester, instance);

    await sendChatQuestion(tester, 'What did I pay for water?');
    await tester.pumpAndSettle();

    expect(find.text('Water bill'), findsOneWidget);
    // Marker 1 is linked to its Source; 7 is no Source and stays text.
    expect(find.byTooltip('Source 1: Water bill'), findsOneWidget);
    expect(find.byTooltip(RegExp('Source 7')), findsNothing);
    expect(
      find.textContaining('See also [7].', findRichText: true),
      findsOneWidget,
    );
  });

  group('errors show inline in the conversation with a Try again action', () {
    testWidgets('chat switched off on the Instance', (tester) async {
      final instance = FakeInstance();
      await openArchiveChat(tester, instance);
      instance.ragEnabled = false;

      await sendChatQuestion(tester, 'q');
      await tester.pumpAndSettle();

      expect(
        find.text('Chat is switched off on your Paperless-AI Instance.'),
        findsOneWidget,
      );
      _expectInlineFailure(
        tester,
        find.textContaining('Paperless-AI Instance'),
      );
      expect(find.byTooltip('Copy answer'), findsNothing);
      expect(find.byTooltip('Share answer'), findsNothing);
      // One way to ask again: the inline action, not a second button.
      expect(find.byTooltip('Regenerate answer'), findsNothing);
    });

    testWidgets('no AI provider configured', (tester) async {
      final instance = FakeInstance()..aiConfigured = false;
      await openArchiveChat(tester, instance);

      await sendChatQuestion(tester, 'q');
      await tester.pumpAndSettle();

      expect(
        find.text(
          'No AI provider is set up on your Paperless-AI Instance. '
          'An administrator needs to configure one.',
        ),
        findsOneWidget,
      );
      _expectInlineFailure(
        tester,
        find.textContaining('Paperless-AI Instance'),
      );
    });

    testWidgets('rate limited', (tester) async {
      final instance = FakeInstance();
      await openArchiveChat(tester, instance);
      instance.keys[FakeInstance.validKey] = instance
          .keys[FakeInstance.validKey]!
          .copyWith(rateLimited: true);

      await sendChatQuestion(tester, 'q');
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Too many requests with this API Key. Try again in 12 seconds.',
        ),
        findsOneWidget,
      );
      _expectInlineFailure(tester, find.textContaining('Too many requests'));
    });

    testWidgets('an error while answering', (tester) async {
      final instance = FakeInstance()
        ..chatChunks = [FakeSse.error('Invalid API key for the provider')];
      await openArchiveChat(tester, instance);

      await sendChatQuestion(tester, 'q');
      await tester.pumpAndSettle();

      expect(
        find.text(
          'The Instance could not answer: Invalid API key for the provider',
        ),
        findsOneWidget,
      );
    });

    testWidgets('an answer that is cut off', (tester) async {
      final instance = FakeInstance()..chatChunks = [FakeSse.delta('Half')];
      await openArchiveChat(tester, instance);

      await sendChatQuestion(tester, 'q');
      await _letStreamClose(tester);
      expect(find.text('Half', findRichText: true), findsOneWidget);
      expect(
        find.text('The answer was cut off before it was finished.'),
        findsOneWidget,
      );
      // Copy and Share are for completed and stopped answers only.
      expect(find.byTooltip('Copy answer'), findsNothing);
      expect(find.byTooltip('Share answer'), findsNothing);
      _expectInlineFailure(tester, find.textContaining('cut off'));
    });

    testWidgets('network failure, then Try again', (tester) async {
      final instance = FakeInstance();
      await openArchiveChat(tester, instance);
      instance.networkFailure = FakeNetworkFailure.unreachable;

      await sendChatQuestion(tester, 'Where is my lease?');
      await tester.pumpAndSettle();
      expect(find.textContaining('cannot be reached'), findsOneWidget);

      instance.networkFailure = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();

      expect(find.textContaining('cannot be reached'), findsNothing);
      expect(find.text('Where is my lease?'), findsOneWidget);
      expect(
        find.text('No Document mentions that.', findRichText: true),
        findsOneWidget,
      );
    });
  });

  testWidgets('an earlier failure keeps its reason but no Try again once '
      'another question was asked', (tester) async {
    final instance = FakeInstance();
    await openArchiveChat(tester, instance);
    instance.networkFailure = FakeNetworkFailure.unreachable;
    await sendChatQuestion(tester, 'Where is my lease?');
    await tester.pumpAndSettle();
    expect(find.text('Try again'), findsOneWidget);

    instance.networkFailure = null;
    await sendChatQuestion(tester, 'Any bills?');
    await tester.pumpAndSettle();

    expect(find.textContaining('cannot be reached'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('a key that loses the chat permission gets it explained', (
    tester,
  ) async {
    final instance = FakeInstance();
    await openArchiveChat(tester, instance);
    instance.keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'read'});

    await sendChatQuestion(tester, 'q');
    await tester.pumpAndSettle();

    expect(
      find.text('Your API Key lacks the chat permission.'),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('the Chat tab gives the reason when chat is off', (tester) async {
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: FakeInstance(ragEnabled: false),
      store: FakeCredentialStore(fakeInstanceCredentials),
    );

    await openTab(tester, 'Chat');

    expect(find.byType(TextField), findsNothing);
    expect(find.text('Chat is switched off on this Instance.'), findsOneWidget);
  });

  testWidgets('works in German', (tester) async {
    final instance = FakeInstance()..aiConfigured = false;
    await openArchiveChat(tester, instance, locale: const Locale('de'));

    expect(find.text('Frag dein Archiv'), findsOneWidget);
    await sendChatQuestion(tester, 'Was habe ich bezahlt?');
    await tester.pumpAndSettle();

    expect(find.text('Erneut versuchen'), findsOneWidget);
  });

  testWidgets('translates known server status messages in German', (
    tester,
  ) async {
    final stream = StreamController<String>();
    final instance = FakeInstance()..chatStream = stream;
    await openArchiveChat(tester, instance, locale: const Locale('de'));

    await sendChatQuestion(tester, 'Was habe ich bezahlt?');

    stream.add(FakeSse.status('Understanding the question…'));
    await letAnswerArrive(tester);
    expect(find.text('Frage wird verstanden …'), findsOneWidget);

    stream.add(FakeSse.status('Searching documents…'));
    await letAnswerArrive(tester);
    expect(find.text('Dokumente werden durchsucht …'), findsOneWidget);

    stream.add(FakeSse.status('Writing answer…'));
    await letAnswerArrive(tester);
    expect(find.text('Antwort wird geschrieben …'), findsOneWidget);

    stream.add(FakeSse.status('Custom server status'));
    await letAnswerArrive(tester);
    expect(find.text('Custom server status'), findsOneWidget);

    stream
      ..add(FakeSse.delta('Fertig.'))
      ..add(FakeSse.done())
      ..close();
    await tester.pumpAndSettle();
  });
}
