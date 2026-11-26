import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

Future<void> _openChat(WidgetTester tester, FakeInstance instance) async {
  await pumpTestApp(
    tester,
    locale: const Locale('en'),
    instance: instance,
    store: FakeCredentialStore(_credentials),
  );
  await tester.tap(find.text('Archive Chat'));
  await tester.pumpAndSettle();
}

/// Types [question] and sends it, then lets the answer arrive as far as
/// the Instance has sent it. Never settles: an answer may still stream.
Future<void> _ask(WidgetTester tester, String question) async {
  await tester.enterText(find.byType(TextField), question);
  await tester.testTextInput.receiveAction(TextInputAction.send);
  await _arrive(tester);
}

Future<void> _arrive(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
}

/// The bottom edge of the conversation: the top of the message field.
double _conversationBottom(WidgetTester tester) =>
    tester.getTopLeft(find.byType(TextField)).dy;

/// Streams paragraphs `Point from.` up to `Point to.` of a long answer.
Future<void> _streamPoints(
  WidgetTester tester,
  StreamController<String> stream,
  int from,
  int to,
) async {
  for (var i = from; i <= to; i++) {
    stream.add(FakeSse.delta('Point $i.\n\n'));
    await _arrive(tester);
  }
}

/// The text that holds paragraph `Point n.` of the answer.
Finder _point(int n) => find.textContaining('Point $n.', findRichText: true);

/// Whether the bottom of [finder] lies inside the conversation, between
/// the app bar and the message field.
bool _inView(WidgetTester tester, Finder finder) {
  final bottom = tester.getBottomLeft(finder.last).dy;
  return bottom > kToolbarHeight && bottom <= _conversationBottom(tester);
}

double _scrollOffset(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels;

void main() {
  testWidgets('a short conversation starts at the top, not at the bottom', (
    tester,
  ) async {
    final instance = FakeInstance();
    await _openChat(tester, instance);

    await _ask(tester, 'Where is my lease?');
    await tester.pumpAndSettle();

    final question = tester.getTopLeft(find.text('Where is my lease?')).dy;
    final answer = tester
        .getTopLeft(
          find.text('No Document mentions that.', findRichText: true),
        )
        .dy;
    expect(question, lessThan(answer));
    // Right under the app bar, far from the message field.
    expect(question, lessThan(_conversationBottom(tester) / 2));
  });

  testWidgets('a streaming answer is followed while the user stays at the '
      'bottom', (tester) async {
    final stream = StreamController<String>();
    final instance = FakeInstance()..chatStream = stream;
    await _openChat(tester, instance);

    await _ask(tester, 'Tell me everything');
    await _streamPoints(tester, stream, 1, 40);

    expect(_inView(tester, _point(40)), isTrue);
  });

  testWidgets('scrolling up stops following the answer, and the jump '
      'button leads back to it', (tester) async {
    final stream = StreamController<String>();
    final instance = FakeInstance()..chatStream = stream;
    await _openChat(tester, instance);
    await _ask(tester, 'Tell me everything');
    await _streamPoints(tester, stream, 1, 40);
    expect(find.byTooltip('Jump to latest'), findsNothing);

    // The user drags the conversation down to read earlier text.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 300));
    await tester.pump();
    final reading = _scrollOffset(tester);

    await _streamPoints(tester, stream, 41, 60);
    expect(_scrollOffset(tester), reading);
    expect(_inView(tester, _point(60)), isFalse);
    expect(find.byTooltip('Jump to latest'), findsOneWidget);

    await tester.tap(find.byTooltip('Jump to latest'));
    // The answer still streams, so nothing settles: let the jump play.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(_inView(tester, _point(60)), isTrue);
    expect(find.byTooltip('Jump to latest'), findsNothing);

    // At the bottom again, the answer is followed again.
    await _streamPoints(tester, stream, 61, 80);
    expect(_inView(tester, _point(80)), isTrue);
  });

  testWidgets('a nudge up near the bottom shows no jump button until the '
      'end is out of reach', (tester) async {
    final stream = StreamController<String>();
    final instance = FakeInstance()..chatStream = stream;
    await _openChat(tester, instance);
    await _ask(tester, 'Tell me everything');
    await _streamPoints(tester, stream, 1, 40);

    // A small drag down, still within reach of the end.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 40));
    // The answer still streams, so nothing settles: let the drag end.
    await tester.pump(const Duration(seconds: 1));
    expect(find.byTooltip('Jump to latest'), findsNothing);

    // Following has paused, so the growing answer moves the end away.
    await _streamPoints(tester, stream, 41, 60);
    await tester.pump(const Duration(seconds: 1));
    expect(_inView(tester, _point(60)), isFalse);
    expect(find.byTooltip('Jump to latest'), findsOneWidget);
  });

  testWidgets('the Instance is shown thinking until text arrives, then '
      'answering until it is done', (tester) async {
    final semantics = tester.ensureSemantics();
    final stream = StreamController<String>();
    final instance = FakeInstance()..chatStream = stream;
    await _openChat(tester, instance);

    await _ask(tester, 'What did I pay for water?');
    expect(find.bySemanticsLabel('Thinking'), findsOneWidget);
    expect(find.bySemanticsLabel('Answer arriving'), findsNothing);

    stream.add(FakeSse.status('Searching documents…'));
    await _arrive(tester);
    expect(find.bySemanticsLabel('Thinking'), findsOneWidget);
    expect(find.text('Searching documents…'), findsOneWidget);

    stream.add(FakeSse.delta('You paid 40 EUR.'));
    await _arrive(tester);
    expect(find.bySemanticsLabel('Thinking'), findsNothing);
    expect(find.bySemanticsLabel('Answer arriving'), findsOneWidget);

    stream
      ..add(FakeSse.done())
      ..close();
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Thinking'), findsNothing);
    expect(find.bySemanticsLabel('Answer arriving'), findsNothing);
    semantics.dispose();
  });

  group('answers use the width of the screen up to a reading width', () {
    final longAnswer = List.filled(120, 'word').join(' ');

    Future<Rect> answerOn(WidgetTester tester, Size size) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final instance = FakeInstance()
        ..chatChunks = [FakeSse.delta(longAnswer), FakeSse.done()];
      await _openChat(tester, instance);
      await _ask(tester, 'q');
      await tester.pumpAndSettle();
      return tester.getRect(find.text(longAnswer, findRichText: true));
    }

    testWidgets('on a phone the answer spans the screen', (tester) async {
      final answer = await answerOn(tester, const Size(400, 860));
      expect(answer.width, greaterThan(400 - 2 * 24));
    });

    testWidgets('on a tablet the answer is centred at a reading width', (
      tester,
    ) async {
      final answer = await answerOn(tester, const Size(1280, 800));
      expect(answer.width, lessThanOrEqualTo(760));
      expect(answer.width, greaterThan(600));
      final field = tester.getRect(find.byType(TextField));
      expect(answer.center.dx, closeTo(1280 / 2, 1));
      expect(field.width, lessThan(760));
    });
  });
}
