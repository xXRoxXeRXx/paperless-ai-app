import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_brand.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_frame.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_message_field.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/chat_event.dart';
import 'chat_answer_text.dart';
import 'chat_controller.dart';
import 'chat_empty_view.dart';
import 'chat_message_actions.dart';
import 'chat_sources.dart';

/// A whole conversation: the messages, oldest at the top, and the
/// question field with its send and stop button. Works for any
/// [ChatController], so Archive Chat and Document Chat share it.
///
/// While the user stays at the bottom, a growing answer is followed. As
/// soon as they scroll up it is not, and once the end is out of reach a
/// button leads back down.
class ChatConversationView extends ConsumerStatefulWidget {
  const ChatConversationView({
    super.key,
    required this.chat,
    required this.emptyTitle,
    required this.emptyMessage,
    this.starterPrompts = const [],
  });

  /// The conversation to show and drive.
  final NotifierProvider<ChatController, ChatConversation> chat;

  /// Shown before the first question.
  final String emptyTitle;
  final String emptyMessage;

  /// Questions offered before the first one; tapping one asks it.
  final List<ChatStarterPrompt> starterPrompts;

  @override
  ConsumerState<ChatConversationView> createState() =>
      _ChatConversationViewState();
}

class _ChatConversationViewState extends ConsumerState<ChatConversationView> {
  /// How close to the end still counts as being at the bottom.
  static const _bottomSlack = AppSpacingTokens.xxl;

  /// Room at the sides of the messages on a phone; a little less than
  /// elsewhere, as answers bring their own frame.
  static const _sideGutter = AppSpacingTokens.sm + AppSpacingTokens.xs;

  final _scroll = ScrollController();

  /// The user is at the bottom, so new text is followed.
  bool _anchored = true;

  /// The end of the conversation is farther away than [_bottomSlack].
  bool _farFromEnd = false;

  @override
  void initState() {
    super.initState();
    // A conversation opened again starts at its latest message.
    if (ref.read(widget.chat).messages.isNotEmpty) _followBottom();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _setAnchored(bool anchored) {
    if (anchored != _anchored) setState(() => _anchored = anchored);
  }

  /// Keeps the end of the conversation in view after the next layout,
  /// again as long as the list's length is still settling.
  void _followBottom([int tries = 5]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_anchored || !_scroll.hasClients) return;
      final position = _scroll.position;
      if (position.pixels >= position.maxScrollExtent) return;
      _scroll.jumpTo(position.maxScrollExtent);
      if (tries > 1) _followBottom(tries - 1);
    });
  }

  void _onChanged(ChatConversation? before, ChatConversation now) {
    final previous = before?.messages ?? const <ChatMessage>[];
    // A question was just asked (or asked again): show its answer.
    final asked = now.isAnswering && !(before?.isAnswering ?? false);
    // Another conversation was opened, or a new one started.
    final replaced =
        now.messages.length < previous.length ||
        (previous.isNotEmpty &&
            now.messages.isNotEmpty &&
            !identical(previous.first, now.messages.first));
    if (asked || replaced) _setAnchored(true);
    if (_anchored) _followBottom();
  }

  /// Notes whether the end is out of reach, after a scroll or when the
  /// content grows or shrinks.
  void _measure(ScrollMetrics metrics) {
    final far = metrics.extentAfter > _bottomSlack;
    if (far != _farFromEnd) setState(() => _farFromEnd = far);
  }

  bool _onMetricsChanged(ScrollMetricsNotification notification) {
    if (notification.depth == 0) _measure(notification.metrics);
    return false;
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    _measure(notification.metrics);
    if (notification is! ScrollUpdateNotification) return false;
    final delta = notification.scrollDelta ?? 0;
    if (delta < 0) {
      // Up, towards older messages: stop following at once.
      _setAnchored(false);
    } else if (delta > 0 && notification.metrics.extentAfter <= _bottomSlack) {
      // Back down at the end: follow again.
      _setAnchored(true);
    }
    return false;
  }

  /// Padding that keeps the messages within the reading width, centred
  /// on wide screens, while the whole width still scrolls.
  static EdgeInsets _readingPadding(double width) {
    final side = (width - AppBreakpoints.readingWidth) / 2;
    return EdgeInsets.symmetric(
      horizontal: side > _sideGutter ? side : _sideGutter,
      vertical: AppSpacingTokens.md,
    );
  }

  /// Scrolls down to the latest message and follows it again; at once
  /// when the device asks for less motion.
  Future<void> _jumpToLatest() async {
    _setAnchored(true);
    if (!_scroll.hasClients) return;
    final end = _scroll.position.maxScrollExtent;
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(end);
    } else {
      await _scroll.animateTo(
        end,
        duration: AppMotionTokens.medium,
        curve: AppMotionTokens.standard,
      );
    }
    _followBottom();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    ref.listen(widget.chat, _onChanged);
    final conversation = ref.watch(widget.chat);
    final controller = ref.read(widget.chat.notifier);
    final messages = conversation.messages;

    return Column(
      children: [
        Expanded(
          child: messages.isEmpty
              ? ChatEmptyView(
                  title: widget.emptyTitle,
                  message: widget.emptyMessage,
                  prompts: widget.starterPrompts,
                  onAsk: controller.ask,
                )
              : Stack(
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) =>
                          NotificationListener<ScrollMetricsNotification>(
                            onNotification: _onMetricsChanged,
                            child: NotificationListener<ScrollNotification>(
                              onNotification: _onScroll,
                              child: ListView.builder(
                                controller: _scroll,
                                padding: _readingPadding(constraints.maxWidth),
                                itemCount: messages.length,
                                itemBuilder: (context, position) {
                                  final message = messages[position];
                                  return message.role == ChatRole.user
                                      ? _Question(message.text)
                                      : _Answer(
                                          answer: message,
                                          onRegenerate:
                                              position == messages.length - 1 &&
                                                  conversation.canRegenerate
                                              ? controller.regenerate
                                              : null,
                                        );
                                },
                              ),
                            ),
                          ),
                    ),
                    PositionedDirectional(
                      end: AppSpacingTokens.md,
                      bottom: AppSpacingTokens.sm,
                      child: AnimatedSwitcher(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : AppMotionTokens.short,
                        transitionBuilder: (child, animation) =>
                            ScaleTransition(scale: animation, child: child),
                        // Following may pause on a nudge up; the button
                        // waits until the end is actually out of reach.
                        child: _anchored || !_farFromEnd
                            ? const SizedBox.shrink()
                            : AppIconButton.tonal(
                                icon: Icons.arrow_downward,
                                tooltip: l10n.chatJumpToLatest,
                                onPressed: _jumpToLatest,
                              ),
                      ),
                    ),
                  ],
                ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacingTokens.md,
              AppSpacingTokens.sm,
              AppSpacingTokens.md,
              AppSpacingTokens.md,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppBreakpoints.readingWidth,
                ),
                child: AppMessageField(
                  hint: l10n.chatInputHint,
                  sendTooltip: l10n.chatSend,
                  stopTooltip: l10n.chatStop,
                  busy: conversation.isAnswering,
                  onSend: controller.ask,
                  onStop: controller.stop,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A question of the user, as a bubble on the right; a long press copies
/// it.
class _Question extends StatelessWidget {
  const _Question(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final ink = context.ink;
    return LayoutBuilder(
      builder: (context, constraints) => Align(
        alignment: AlignmentDirectional.centerEnd,
        child: ChatCopyableQuestion(
          text: text,
          child: Container(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.8),
            margin: const EdgeInsets.symmetric(vertical: AppSpacingTokens.sm),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacingTokens.md,
              vertical: AppSpacingTokens.sm,
            ),
            // The accent fill, with the corner towards the sender tucked
            // in like a speech bubble.
            decoration: BoxDecoration(
              color: ink.accent,
              borderRadius: const BorderRadiusDirectional.only(
                topStart: Radius.circular(AppShapeTokens.large),
                topEnd: Radius.circular(AppShapeTokens.large),
                bottomStart: Radius.circular(AppShapeTokens.large),
                bottomEnd: Radius.circular(AppShapeTokens.extraSmall),
              ),
            ),
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyLarge
                  ?.copyWith(color: ink.onAccent),
            ),
          ),
        ),
      ),
    );
  }
}

/// An answer of the Instance: progress line, text with markers, its state
/// and the Sources it cites.
class _Answer extends StatelessWidget {
  const _Answer({required this.answer, required this.onRegenerate});

  final ChatMessage answer;

  /// Asks the question again in place of this answer; null unless it is
  /// the latest answer and has ended.
  final VoidCallback? onRegenerate;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final progress = answer.progress;
    final streaming = answer.state == AnswerState.streaming;
    final waiting = streaming && answer.text.isEmpty;
    final failed = answer.state == AnswerState.failed;

    final body = [
      if (waiting)
        Row(
          children: [
            _PulsingDots(label: l10n.chatThinking),
            if (progress != null) ...[
              const SizedBox(width: AppSpacingTokens.sm),
              Flexible(child: Text(progress, style: muted)),
            ],
          ],
        ),
      if (answer.text.isNotEmpty)
        ChatAnswerText(
          text: answer.text,
          sources: answer.sources,
          onOpenSource: (source) => showSourcePreview(context, source),
        ),
      if (streaming && !waiting) ...[
        const SizedBox(height: AppSpacingTokens.xs),
        _PulsingDots(label: l10n.chatAnswerArriving, count: 1),
      ],
      if (answer.state == AnswerState.stopped) ...[
        const SizedBox(height: AppSpacingTokens.xs),
        Text(l10n.chatStopped, style: muted),
      ],
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacingTokens.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _AnswerHeader(),
          const SizedBox(height: AppSpacingTokens.xs),
          if (body.isNotEmpty) _AnswerFrame(children: body),
          if (failed)
            _AnswerFailure(
              text: chatFailureText(l10n, answer.failure),
              onTryAgain: onRegenerate,
            ),
          // A failed answer is only asked again, by its Try again.
          if (!streaming && !failed)
            ChatAnswerActions(
              text: answer.text.isNotEmpty ? answer.text : null,
              onRegenerate: onRegenerate,
            ),
          if (answer.sources.isNotEmpty) ChatSourceChips(answer.sources),
        ],
      ),
    );
  }
}

/// Why an answer failed, in one compact row under it: an error icon, the
/// reason and, while it can be asked again, a Try again action.
class _AnswerFailure extends StatelessWidget {
  const _AnswerFailure({required this.text, required this.onTryAgain});

  final String text;

  /// Asks the question again; null hides the action.
  final VoidCallback? onTryAgain;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacingTokens.sm),
      child: Row(
        children: [
          Icon(
            Icons.error_outline,
            size: AppSizeTokens.iconSmall,
            color: colors.error,
          ),
          const SizedBox(width: AppSpacingTokens.sm),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          if (onTryAgain case final onTryAgain?) ...[
            const SizedBox(width: AppSpacingTokens.sm),
            AppButton(
              label: AppLocalizations.of(context).tryAgain,
              icon: Icons.refresh,
              style: AppButtonStyle.text,
              onPressed: onTryAgain,
            ),
          ],
        ],
      ),
    );
  }
}

/// The badge over every answer: the Paperless-AI mark in the accent
/// gradient and the name, so answers read apart from questions at a
/// glance.
class _AnswerHeader extends StatelessWidget {
  const _AnswerHeader();

  static const _mark = AppSizeTokens.iconSmall + AppSpacingTokens.xs;

  @override
  Widget build(BuildContext context) {
    final ink = context.ink;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const AppAiMark(
          size: _mark,
          iconSize: AppSizeTokens.iconSmall - AppSpacingTokens.xs,
        ),
        const SizedBox(width: AppSpacingTokens.sm),
        Text(
          AppWordmark.name,
          style: Theme.of(context).textTheme.labelLarge
              ?.copyWith(color: ink.text, fontWeight: AppTypeTokens.emphasis),
        ),
      ],
    );
  }
}

/// The Ink frame around the text of an answer: the surface with a
/// hairline, its corner towards the badge tucked in. Kept snug, so the
/// answer still spans the width of a phone.
class _AnswerFrame extends StatelessWidget {
  const _AnswerFrame({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return AppFrame(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacingTokens.sm + AppSpacingTokens.xxs,
        vertical: AppSpacingTokens.sm,
      ),
      borderRadius: const BorderRadiusDirectional.only(
        topStart: Radius.circular(AppShapeTokens.extraSmall),
        topEnd: Radius.circular(AppShapeTokens.medium),
        bottomStart: Radius.circular(AppShapeTokens.medium),
        bottomEnd: Radius.circular(AppShapeTokens.medium),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }
}

/// A lively sign that the Instance is at work: [count] small accent dots
/// that hop and brighten one after the other, rising on the expressive
/// spring curve. Holds still when the device asks for less motion.
/// Screen readers read [label].
class _PulsingDots extends StatefulWidget {
  const _PulsingDots({required this.label, this.count = 3});

  final String label;
  final int count;

  @override
  State<_PulsingDots> createState() => _PulsingDotsState();
}

class _PulsingDotsState extends State<_PulsingDots>
    with SingleTickerProviderStateMixin {
  static const _dot = AppSpacingTokens.sm;

  /// How high a dot hops, at the top of its spring.
  static const _hop = AppSpacingTokens.xs + AppSpacingTokens.xxs;

  /// The part of a cycle each dot spends in the air; it rests the rest.
  static const _airborne = 0.6;

  late final _pulse = AnimationController(
    vsync: this,
    duration: AppMotionTokens.pulse,
  );

  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    if (_still) {
      _pulse
        ..stop()
        ..value = 0.5;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  /// Where dot [index] is in its own hop at [t]: 0 at rest, 1 at the top,
  /// beyond 1 while the spring overshoots.
  double _lift(int index, double t) {
    final phase = (t - index / (widget.count + 2)) % 1 / _airborne;
    if (phase >= 1) return 0;
    return phase < 0.5
        ? AppMotionTokens.springy.transform(phase * 2)
        : 1 - Curves.easeIn.transform((phase - 0.5) * 2);
  }

  @override
  Widget build(BuildContext context) {
    final color = context.ink.accent;
    return Semantics(
      container: true,
      label: widget.label,
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (context, _) => SizedBox(
            height: _dot + _hop * 1.5,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < widget.count; i++)
                  _still
                      // At rest, each a little brighter than the last.
                      ? _dotAt(color, 0, (i + 1) / widget.count)
                      : _dotAt(color, _lift(i, _pulse.value)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// A dot raised by [lift], as bright as [glow] (by default its lift).
  Widget _dotAt(Color color, double lift, [double? glow]) =>
      Transform.translate(
        offset: Offset(0, -_hop * lift),
        child: Container(
          width: _dot,
          height: _dot,
          margin: const EdgeInsetsDirectional.only(end: AppSpacingTokens.xs),
          decoration: BoxDecoration(
            color: color.withValues(
              alpha: 0.35 + 0.65 * (glow ?? lift).clamp(0.0, 1.0),
            ),
            shape: BoxShape.circle,
          ),
        ),
      );
}

/// The translated reason a chat answer failed.
String chatFailureText(AppLocalizations l10n, Object? failure) =>
    switch (failure) {
      ConflictError(code: 'not_configured') => l10n.chatErrorNotConfigured,
      ConflictError() => l10n.chatErrorDisabled,
      ChatStreamError(:final message) => l10n.chatErrorAnswer(message),
      ChatInterrupted() => l10n.chatErrorInterrupted,
      NotFoundError() => l10n.chatErrorDocumentUnavailable,
      _ => errorText(l10n, failure),
    };
