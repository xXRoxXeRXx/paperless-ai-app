import '../../../core/theme/app_tokens.dart';
import 'chat_controller.dart';

/// Tracks whether a conversation list is anchored to the latest message and
/// whether the jump-to-latest button should be shown.
///
/// While [anchored] is true, new content is followed automatically. Any upward
/// scroll pauses following immediately; scrolling back within [bottomSlack] of
/// the end, asking a new question, or switching conversations re-anchors it.
class ChatScrollAnchor {
  ChatScrollAnchor({this.bottomSlack = AppSpacingTokens.xxl});

  /// How close to the end still counts as being at the bottom.
  final double bottomSlack;

  bool _anchored = true;
  bool _farFromEnd = false;

  /// The user is at the bottom, so new text is followed.
  bool get anchored => _anchored;

  /// The end of the conversation is farther away than [bottomSlack].
  bool get farFromEnd => _farFromEnd;

  /// Whether the jump-to-latest button should be visible.
  ///
  /// Following may pause on a slight nudge up; the button waits until the end
  /// is actually out of reach.
  bool get showJumpToLatest => !_anchored && _farFromEnd;

  /// Marks the list as anchored to the end. Returns `true` if state changed.
  bool anchor() {
    if (_anchored) return false;
    _anchored = true;
    return true;
  }

  /// Updates [farFromEnd] from the current scroll [extentAfter].
  /// Returns `true` if state changed.
  bool onMetrics({required double extentAfter}) {
    final far = extentAfter > bottomSlack;
    if (far == _farFromEnd) return false;
    _farFromEnd = far;
    return true;
  }

  /// Handles a scroll update with [delta] and [extentAfter].
  /// Returns `true` if [anchored] or [farFromEnd] changed.
  bool onScrollUpdate({required double delta, required double extentAfter}) {
    var changed = onMetrics(extentAfter: extentAfter);
    if (delta < 0) {
      // Up, towards older messages: stop following at once.
      if (_anchored) {
        _anchored = false;
        changed = true;
      }
    } else if (delta > 0 && extentAfter <= bottomSlack) {
      // Back down at the end: follow again.
      if (!_anchored) {
        _anchored = true;
        changed = true;
      }
    }
    return changed;
  }

  /// Handles a conversation state update.
  ///
  /// Re-anchors when a new answer begins or the conversation is replaced,
  /// and reports whether state changed and whether the view should follow the
  /// bottom.
  ({bool changed, bool shouldFollow}) onConversationChanged(
    ChatConversation? before,
    ChatConversation now,
  ) {
    final previous = before?.messages ?? const <ChatMessage>[];
    // A question was just asked (or asked again): show its answer.
    final asked = now.isAnswering && !(before?.isAnswering ?? false);
    // Another conversation was opened, or a new one started.
    final replaced =
        now.messages.length < previous.length ||
        (previous.isNotEmpty &&
            now.messages.isNotEmpty &&
            !identical(previous.first, now.messages.first));
    final changed = (asked || replaced) && anchor();
    return (changed: changed, shouldFollow: _anchored);
  }
}
