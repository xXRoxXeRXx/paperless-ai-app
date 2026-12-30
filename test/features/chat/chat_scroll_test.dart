import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/widgets/app_navigation_rail.dart';
import 'package:paperless_ai/features/chat/data/chat_event.dart';
import 'package:paperless_ai/features/chat/data/chat_repository.dart';
import 'package:paperless_ai/features/chat/presentation/chat_controller.dart';

import '../../support/archive_chat.dart';
import '../../support/fake_instance.dart';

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
    await letAnswerArrive(tester);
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

double _scrollOffset(WidgetTester tester) => tester
    .state<ScrollableState>(find.byType(Scrollable).first)
    .position
    .pixels;

/// Archive Chat that can lose its connection: while [offline], no answer
/// can be started, so an attempt fails at once.
class _DroppingArchiveChat extends ArchiveChatController {
  static bool offline = false;

  @override
  Stream<ChatEvent>? openAnswer(String question, List<ChatTurn> history) =>
      offline ? null : super.openAnswer(question, history);
}

/// A long answer, `Point 1.` to `Point n.`, that arrives at once and
/// cites one Source.
List<String> _longAnswer(int n) => [
  FakeSse.sources(const [
    FakeSemanticSource(8, title: 'Water bill', score: 0.81),
  ]),
  FakeSse.delta([for (var i = 1; i <= n; i++) 'Point $i.'].join('\n\n')),
  FakeSse.done(),
];

void main() {
  testWidgets('a short conversation starts at the top, not at the bottom', (
    tester,
  ) async {
    final instance = FakeInstance();
    await openArchiveChat(tester, instance);

    await sendChatQuestion(tester, 'Where is my lease?');
    await tester.pumpAndSettle();

    final question = tester.getTopLeft(find.text('Where is my lease?')).dy;
    final answer = tester
        .getTopLeft(find.text('No Document mentions that.', findRichText: true))
        .dy;
    expect(question, lessThan(answer));
    // Right under the app bar, far from the message field.
    expect(question, lessThan(_conversationBottom(tester) / 2));
  });

  testWidgets('the latest answer stays in view when the keyboard opens', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 900);
    addTearDown(tester.view.reset);
    final instance = FakeInstance()..chatChunks = _longAnswer(30);
    await openArchiveChat(tester, instance);
    await sendChatQuestion(tester, 'Everything?');
    await tester.pumpAndSettle();
    expect(_inView(tester, _point(30)), isTrue);

    // The keyboard takes the lower part of the screen.
    tester.view.viewInsets = const FakeViewPadding(bottom: 350);
    await tester.pumpAndSettle();

    expect(_inView(tester, _point(30)), isTrue);
    expect(find.byTooltip('Jump to latest'), findsNothing);
  });

  testWidgets('scrolled up, the keyboard opening leaves the place alone', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 900);
    addTearDown(tester.view.reset);
    final instance = FakeInstance()..chatChunks = _longAnswer(30);
    await openArchiveChat(tester, instance);
    await sendChatQuestion(tester, 'Everything?');
    await tester.pumpAndSettle();
    await tester.drag(_point(28), const Offset(0, 500));
    await tester.pumpAndSettle();
    final offset = _scrollOffset(tester);

    tester.view.viewInsets = const FakeViewPadding(bottom: 350);
    await tester.pumpAndSettle();

    expect(_scrollOffset(tester), offset);
    expect(find.byTooltip('Jump to latest'), findsOneWidget);
  });

  testWidgets('a streaming answer is followed while the user stays at the '
      'bottom', (tester) async {
    final stream = StreamController<String>();
    final instance = FakeInstance()..chatStream = stream;
    await openArchiveChat(tester, instance);

    await sendChatQuestion(tester, 'Tell me everything');
    await _streamPoints(tester, stream, 1, 40);

    expect(_inView(tester, _point(40)), isTrue);
  });

  testWidgets('scrolling up stops following the answer, and the jump '
      'button leads back to it', (tester) async {
    final stream = StreamController<String>();
    final instance = FakeInstance()..chatStream = stream;
    await openArchiveChat(tester, instance);
    await sendChatQuestion(tester, 'Tell me everything');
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

  testWidgets('with animations turned off on the device, the jump to the '
      'latest message is instant', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final instance = FakeInstance()..chatChunks = _longAnswer(60);
    await openArchiveChat(tester, instance);
    await sendChatQuestion(tester, 'Tell me everything');
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 1500));
    await tester.pumpAndSettle();
    expect(_inView(tester, _point(60)), isFalse);

    await tester.tap(find.byTooltip('Jump to latest'));
    // A single frame, no time passing: nothing may still be moving.
    await tester.pump();

    expect(_inView(tester, _point(60)), isTrue);
    expect(find.byTooltip('Jump to latest'), findsNothing);
  });

  testWidgets('a nudge up near the bottom shows no jump button until the '
      'end is out of reach', (tester) async {
    final stream = StreamController<String>();
    final instance = FakeInstance()..chatStream = stream;
    await openArchiveChat(tester, instance);
    await sendChatQuestion(tester, 'Tell me everything');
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
    await openArchiveChat(tester, instance);

    await sendChatQuestion(tester, 'What did I pay for water?');
    expect(find.bySemanticsLabel('Thinking'), findsOneWidget);
    expect(find.bySemanticsLabel('Answer arriving'), findsNothing);

    stream.add(FakeSse.status('Searching documents…'));
    await letAnswerArrive(tester);
    expect(find.bySemanticsLabel('Thinking'), findsOneWidget);
    expect(find.text('Searching documents…'), findsOneWidget);

    stream.add(FakeSse.delta('You paid 40 EUR.'));
    await letAnswerArrive(tester);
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
      await openArchiveChat(tester, instance);
      await sendChatQuestion(tester, 'q');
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
      // Centred in what the navigation rail leaves.
      final rail = tester.getRect(find.byType(AppNavigationRail));
      expect(answer.center.dx, closeTo((rail.right + 1280) / 2, 1));
      expect(field.width, lessThan(760));
    });
  });

  group(
    'a question or regenerate that fails at once still shows its error',
    () {
      setUp(() => _DroppingArchiveChat.offline = false);

      Future<void> scrolledUpInLongChat(
        WidgetTester tester,
        FakeInstance instance,
      ) async {
        await openArchiveChat(
          tester,
          instance,
          overrides: [
            archiveChatProvider.overrideWith(_DroppingArchiveChat.new),
          ],
        );
        instance.chatChunks = _longAnswer(40);
        await sendChatQuestion(tester, 'First');
        await tester.pumpAndSettle();
        instance.chatChunks = _longAnswer(40);
        await sendChatQuestion(tester, 'Second');
        await tester.pumpAndSettle();
        // The user drags far up, to the first answer.
        await tester.drag(find.byType(Scrollable).first, const Offset(0, 1500));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Jump to latest'), findsOneWidget);
      }

      testWidgets('asking', (tester) async {
        final instance = FakeInstance();
        await scrolledUpInLongChat(tester, instance);

        _DroppingArchiveChat.offline = true;
        await sendChatQuestion(tester, 'Third');
        await tester.pumpAndSettle();

        expect(
          _inView(tester, find.textContaining('cannot be reached')),
          isTrue,
        );
      });

      testWidgets('regenerating', (tester) async {
        final instance = FakeInstance();
        await scrolledUpInLongChat(tester, instance);
        // Back down far enough to reach Regenerate, above the Source chips at
        // the very end.
        final position = tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position;
        position.jumpTo(position.maxScrollExtent - 60);
        await tester.pumpAndSettle();
        expect(find.byTooltip('Jump to latest'), findsOneWidget);

        _DroppingArchiveChat.offline = true;
        await tester.tap(find.byTooltip('Regenerate answer'));
        await tester.pumpAndSettle();

        expect(
          _inView(tester, find.textContaining('cannot be reached')),
          isTrue,
        );
      });
    },
  );
}
