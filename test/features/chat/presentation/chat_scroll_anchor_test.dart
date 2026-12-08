import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/chat/presentation/chat_controller.dart';
import 'package:paperless_ai/features/chat/presentation/chat_scroll_anchor.dart';

void main() {
  group('ChatScrollAnchor', () {
    test('starts anchored and near the end without jump button', () {
      final anchor = ChatScrollAnchor(bottomSlack: 48);
      expect(anchor.anchored, isTrue);
      expect(anchor.farFromEnd, isFalse);
      expect(anchor.showJumpToLatest, isFalse);
    });

    test(
      'unanchors immediately on upward scroll, shows button only past slack',
      () {
        final anchor = ChatScrollAnchor(bottomSlack: 48);

        // Slight nudge up within slack: stops following, button stays hidden.
        expect(anchor.onScrollUpdate(delta: -4, extentAfter: 20), isTrue);
        expect(anchor.anchored, isFalse);
        expect(anchor.farFromEnd, isFalse);
        expect(anchor.showJumpToLatest, isFalse);

        // Further scroll up past slack: button appears.
        expect(anchor.onScrollUpdate(delta: -40, extentAfter: 60), isTrue);
        expect(anchor.anchored, isFalse);
        expect(anchor.farFromEnd, isTrue);
        expect(anchor.showJumpToLatest, isTrue);

        // Staying past slack reports no change.
        expect(anchor.onScrollUpdate(delta: -10, extentAfter: 70), isFalse);
      },
    );

    test('re-anchors when scrolling down back within bottom slack', () {
      final anchor = ChatScrollAnchor(bottomSlack: 48);
      anchor.onScrollUpdate(delta: -100, extentAfter: 120);
      expect(anchor.showJumpToLatest, isTrue);

      // Scrolling down, still far from end: stays unanchored.
      expect(anchor.onScrollUpdate(delta: 20, extentAfter: 100), isFalse);
      expect(anchor.anchored, isFalse);

      // Scrolling down within slack: re-anchors and hides button.
      expect(anchor.onScrollUpdate(delta: 60, extentAfter: 40), isTrue);
      expect(anchor.anchored, isTrue);
      expect(anchor.farFromEnd, isFalse);
      expect(anchor.showJumpToLatest, isFalse);
    });

    test('onMetrics tracks farFromEnd without changing anchored state', () {
      final anchor = ChatScrollAnchor(bottomSlack: 48);
      // Content grows while still anchored: farFromEnd flips, button stays hidden.
      expect(anchor.onMetrics(extentAfter: 100), isTrue);
      expect(anchor.anchored, isTrue);
      expect(anchor.farFromEnd, isTrue);
      expect(anchor.showJumpToLatest, isFalse);

      // Unanchor without scrolling metrics back: button shows.
      expect(anchor.onScrollUpdate(delta: -1, extentAfter: 100), isTrue);
      expect(anchor.showJumpToLatest, isTrue);

      // Explicit anchor() hides button again.
      expect(anchor.anchor(), isTrue);
      expect(anchor.anchor(), isFalse);
      expect(anchor.showJumpToLatest, isFalse);
    });

    test('onConversationChanged re-anchors when a new answer starts', () {
      final anchor = ChatScrollAnchor(bottomSlack: 48);
      anchor.onScrollUpdate(delta: -50, extentAfter: 100);
      expect(anchor.anchored, isFalse);

      const q1 = ChatMessage.question('First?');
      const a1 = ChatMessage.answer(text: 'Done', state: AnswerState.complete);
      const before = ChatConversation([q1, a1]);
      const now = ChatConversation([
        q1,
        a1,
        ChatMessage.question('Second?'),
        ChatMessage.answer(state: AnswerState.streaming),
      ]);

      final result = anchor.onConversationChanged(before, now);
      expect(result.changed, isTrue);
      expect(result.shouldFollow, isTrue);
      expect(anchor.anchored, isTrue);
    });

    test(
      'onConversationChanged stays unanchored while streaming tokens arrive',
      () {
        final anchor = ChatScrollAnchor(bottomSlack: 48);
        anchor.onScrollUpdate(delta: -50, extentAfter: 100);

        const q1 = ChatMessage.question('First?');
        const before = ChatConversation([
          q1,
          ChatMessage.answer(text: 'Hel', state: AnswerState.streaming),
        ]);
        const now = ChatConversation([
          q1,
          ChatMessage.answer(text: 'Hello', state: AnswerState.streaming),
        ]);

        final result = anchor.onConversationChanged(before, now);
        expect(result.changed, isFalse);
        expect(result.shouldFollow, isFalse);
        expect(anchor.anchored, isFalse);
      },
    );

    test('onConversationChanged re-anchors when conversation is replaced or cleared', () {
      final anchor = ChatScrollAnchor(bottomSlack: 48);
      anchor.onScrollUpdate(delta: -50, extentAfter: 100);

      final q1 = ChatMessage.question('Old');
      final q2 = ChatMessage.question('Other');
      final before = ChatConversation([q1]);
      final replaced = ChatConversation([q2]);

      final result = anchor.onConversationChanged(before, replaced);
      expect(result.changed, isTrue);
      expect(result.shouldFollow, isTrue);
      expect(anchor.anchored, isTrue);

      // Clearing to a shorter list also re-anchors.
      anchor.onScrollUpdate(delta: -50, extentAfter: 100);
      final cleared = anchor.onConversationChanged(
        replaced,
        const ChatConversation(),
      );
      expect(cleared.changed, isTrue);
      expect(cleared.shouldFollow, isTrue);
    });
  });
}
