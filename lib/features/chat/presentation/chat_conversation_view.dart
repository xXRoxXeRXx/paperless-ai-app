import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_message_field.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../core/widgets/app_suggestion_chip.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../documents/presentation/document_row.dart';
import '../../documents/presentation/snippet_text.dart';
import '../data/chat_event.dart';
import 'chat_answer_text.dart';
import 'chat_controller.dart';
import 'chat_message_actions.dart';

/// A whole conversation: the messages, oldest at the top, and the
/// question field with its send and stop button. Works for any
/// [ChatController], so Archive Chat and Document Chat share it.
///
/// While the user stays at the bottom, a growing answer is followed. As
/// soon as they scroll up it is not, and a button leads back down.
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
  final List<String> starterPrompts;

  @override
  ConsumerState<ChatConversationView> createState() =>
      _ChatConversationViewState();
}

class _ChatConversationViewState extends ConsumerState<ChatConversationView> {
  /// How close to the end still counts as being at the bottom.
  static const _bottomSlack = AppSpacingTokens.xxl;

  final _scroll = ScrollController();

  /// The user is at the bottom, so new text is followed.
  bool _anchored = true;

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

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0 || notification is! ScrollUpdateNotification) {
      return false;
    }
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
      horizontal: side > AppSpacingTokens.md ? side : AppSpacingTokens.md,
      vertical: AppSpacingTokens.md,
    );
  }

  /// Scrolls down to the latest message and follows it again.
  Future<void> _jumpToLatest() async {
    _setAnchored(true);
    if (!_scroll.hasClients) return;
    await _scroll.animateTo(
      _scroll.position.maxScrollExtent,
      duration: AppMotionTokens.medium,
      curve: AppMotionTokens.standard,
    );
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
              ? AppStateView(
                  icon: Icons.forum_outlined,
                  title: widget.emptyTitle,
                  message: widget.emptyMessage,
                  footer: widget.starterPrompts.isEmpty
                      ? null
                      : Wrap(
                          alignment: WrapAlignment.center,
                          spacing: AppSpacingTokens.sm,
                          runSpacing: AppSpacingTokens.sm,
                          children: [
                            for (final prompt in widget.starterPrompts)
                              AppSuggestionChip(
                                icon: Icons.auto_awesome_outlined,
                                label: prompt,
                                onPressed: () => controller.ask(prompt),
                              ),
                          ],
                        ),
                )
              : Stack(
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) =>
                          NotificationListener<ScrollNotification>(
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
                    PositionedDirectional(
                      end: AppSpacingTokens.md,
                      bottom: AppSpacingTokens.sm,
                      child: AnimatedSwitcher(
                        duration: AppMotionTokens.short,
                        transitionBuilder: (child, animation) =>
                            ScaleTransition(scale: animation, child: child),
                        child: _anchored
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
    final colors = Theme.of(context).colorScheme;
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
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: AppRadii.large,
            ),
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyLarge
                  ?.copyWith(color: colors.onPrimaryContainer),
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

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacingTokens.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
              onOpenSource: (source) => openSource(context, source),
            ),
          if (streaming && !waiting) ...[
            const SizedBox(height: AppSpacingTokens.xs),
            _PulsingDots(label: l10n.chatAnswerArriving, count: 1),
          ],
          if (answer.state == AnswerState.stopped) ...[
            const SizedBox(height: AppSpacingTokens.xs),
            Text(l10n.chatStopped, style: muted),
          ],
          if (answer.state case AnswerState.complete || AnswerState.stopped)
            ChatAnswerActions(text: answer.text, onRegenerate: onRegenerate),
          if (answer.state == AnswerState.failed) ...[
            const SizedBox(height: AppSpacingTokens.sm),
            _Failure(failure: answer.failure, onRetry: onRegenerate),
          ],
          if (answer.sources.isNotEmpty) _Sources(answer.sources),
        ],
      ),
    );
  }
}

/// A calm sign that the Instance is at work: [count] small dots that
/// softly pulse one after the other. Holds still when the device asks for
/// less motion. Screen readers read [label].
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

  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.value = 0.5;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  /// How bright dot [index] is at [t]: each dot rises and falls in turn.
  double _opacity(int index, double t) {
    final phase = (t - index / (widget.count + 1)) % 1;
    final wave = phase < 0.5 ? phase * 2 : (1 - phase) * 2;
    return 0.3 + 0.7 * Curves.easeInOut.transform(wave);
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Semantics(
      container: true,
      label: widget.label,
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (context, _) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < widget.count; i++)
                Container(
                  width: _dot,
                  height: _dot,
                  margin: const EdgeInsetsDirectional.only(
                    end: AppSpacingTokens.xs,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: _opacity(i, _pulse.value)),
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Why an answer failed, with a retry.
class _Failure extends StatelessWidget {
  const _Failure({required this.failure, required this.onRetry});

  final Object? failure;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppCard(
      tone: AppCardTone.error,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(chatFailureText(l10n, failure)),
          if (onRetry != null) ...[
            const SizedBox(height: AppSpacingTokens.sm),
            AppButton(
              label: l10n.tryAgain,
              icon: Icons.refresh,
              style: AppButtonStyle.tonal,
              onPressed: onRetry,
            ),
          ],
        ],
      ),
    );
  }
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

/// Opens the Document of [source] on top of the conversation, so going
/// back returns to the same place in it.
void openSource(BuildContext context, ChatSource source) =>
    context.push(AppRoutes.documentDetail(source.documentId));

/// The Sources under an answer, each with its marker number.
class _Sources extends StatelessWidget {
  const _Sources(this.sources);

  final List<ChatSource> sources;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpacingTokens.md),
        Text(l10n.chatSources, style: Theme.of(context).textTheme.titleSmall),
        for (final source in sources)
          AppListItem(
            inset: false,
            leading: SourceNumberBadge(source.number),
            title: source.title,
            subtitle: _line(context, source),
            below: source.snippet.isEmpty ? null : SnippetText(source.snippet),
            onTap: () => openSource(context, source),
          ),
      ],
    );
  }

  static String? _line(BuildContext context, ChatSource source) {
    final line = documentDateLine(
      context,
      source.created,
      source.correspondent,
    );
    return line.isEmpty ? null : line;
  }
}
