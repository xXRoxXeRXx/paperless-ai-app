import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/links/link_opener.dart';
import '../../../core/theme/app_spring.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_brand.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_message_field.dart';
import '../../../core/widgets/app_pulsing_dots.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/chat_repository.dart';
import 'chat_answer_text.dart';
import 'chat_controller.dart';
import 'chat_disclaimer.dart';
import 'chat_empty_view.dart';
import 'chat_message_actions.dart';
import 'chat_scroll_anchor.dart';
import 'chat_sources.dart';
import 'chat_text.dart';

export 'chat_text.dart' show chatFailureText, chatStatusText;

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
    this.topPadding = 0,
    this.aboveField,
    this.unavailable,
  });

  /// The conversation to show and drive.
  final NotifierProvider<ChatController, ChatConversation> chat;

  /// Shown before the first question.
  final String emptyTitle;
  final String emptyMessage;

  /// Questions offered before the first one; tapping one asks it.
  final List<ChatStarterPrompt> starterPrompts;

  /// Extra top inset (e.g. status bar + floating top actions) so content
  /// starts below sticky controls and scrolls behind the status bar.
  final double topPadding;

  /// Optional widget shown just above the message field in every state of
  /// the conversation, such as the active filter chips: it never scrolls
  /// away, so what goes with the next question stays in sight.
  final Widget? aboveField;

  /// Why nothing can be asked now; shown in place of the question field, so
  /// a conversation kept on the device can still be read.
  final String? unavailable;

  @override
  ConsumerState<ChatConversationView> createState() =>
      _ChatConversationViewState();
}

class _ChatConversationViewState extends ConsumerState<ChatConversationView> {
  /// Room at the sides of the messages on a phone, as on the other
  /// screens.
  static const _sideGutter = AppSpacingTokens.md;

  final _scroll = ScrollController();
  final _anchor = ChatScrollAnchor();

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

  /// Keeps the end of the conversation in view after the next layout,
  /// again as long as the list's length is still settling.
  void _followBottom([int tries = 5]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_anchor.anchored || !_scroll.hasClients) return;
      final position = _scroll.position;
      if (position.pixels >= position.maxScrollExtent) return;
      _scroll.jumpTo(position.maxScrollExtent);
      if (tries > 1) _followBottom(tries - 1);
    });
  }

  void _onChanged(ChatConversation? before, ChatConversation now) {
    final result = _anchor.onConversationChanged(before, now);
    if (result.changed) setState(() {});
    if (result.shouldFollow) _followBottom();
  }

  bool _onMetricsChanged(ScrollMetricsNotification notification) {
    if (notification.depth != 0) return false;
    if (_anchor.onMetrics(extentAfter: notification.metrics.extentAfter)) {
      setState(() {});
    }
    // The list changed size, such as when the keyboard opens and the view
    // gets shorter: while following, the latest message stays in view
    // instead of sliding behind the message field.
    if (_anchor.anchored) _followBottom();
    return false;
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    final changed = notification is ScrollUpdateNotification
        ? _anchor.onScrollUpdate(
            delta: notification.scrollDelta ?? 0,
            extentAfter: notification.metrics.extentAfter,
          )
        : _anchor.onMetrics(extentAfter: notification.metrics.extentAfter);
    if (changed) setState(() {});
    return false;
  }

  /// The side padding that keeps the messages within the reading width,
  /// centred on wide screens, while the whole width still scrolls. Each
  /// message applies it itself, so a row such as the Sources can scroll
  /// sideways across the whole width.
  static EdgeInsets _readingPadding(double width) {
    final side = (width - AppBreakpoints.readingWidth) / 2;
    return EdgeInsets.symmetric(
      horizontal: side > _sideGutter ? side : _sideGutter,
    );
  }

  /// Scrolls down to the latest message and follows it again; at once
  /// when the device asks for less motion.
  Future<void> _jumpToLatest() async {
    if (_anchor.anchor()) setState(() {});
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

  /// Shows the URL in a confirmation dialog before leaving the app to open
  /// a link that came from an AI answer.
  Future<void> _confirmAndOpenLink(BuildContext context, Uri url) async {
    final l10n = AppLocalizations.of(context);
    final opener = ref.read(linkOpenerProvider);
    final confirmed = await showAppConfirmDialog(
      context,
      icon: Icons.open_in_new,
      title: l10n.chatOpenLinkConfirmTitle,
      body: l10n.chatOpenLinkConfirmBody(url.toString()),
      confirmLabel: l10n.chatOpenLinkConfirmButton,
    );
    if (confirmed) await opener.open(url);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    ref.listen(widget.chat, _onChanged);
    final conversation = ref.watch(widget.chat);
    final controller = ref.read(widget.chat.notifier);
    final repository = ref.watch(chatRepositoryProvider);
    final answersFollowUps = repository?.answersFollowUps ?? true;
    final maxQuestionLength = repository?.maxQuestionLength;
    final unavailable = widget.unavailable;
    final messages = conversation.messages;
    final disclaimerPosition = chatDisclaimerPosition(messages);

    // The bottom inset goes to the message field below.
    return SafeArea(
      top: false,
      bottom: false,
      child: Column(
        children: [
          Expanded(
            child: messages.isEmpty
                ? Column(
                    children: [
                      if (widget.topPadding > 0)
                        SizedBox(height: widget.topPadding),
                      Expanded(
                        child: ChatEmptyView(
                          title: widget.emptyTitle,
                          message: [
                            widget.emptyMessage,
                            if (!answersFollowUps) l10n.chatQuestionsStandAlone,
                          ].join('\n\n'),
                          prompts: widget.starterPrompts,
                          onAsk: controller.ask,
                        ),
                      ),
                    ],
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
                                  padding: EdgeInsets.only(
                                    top:
                                        widget.topPadding + AppSpacingTokens.md,
                                    bottom: AppSpacingTokens.md,
                                  ),
                                  itemCount: messages.length,
                                  itemBuilder: (context, position) {
                                    final message = messages[position];
                                    final sides = _readingPadding(
                                      constraints.maxWidth,
                                    );
                                    return message.role == ChatRole.user
                                        ? Padding(
                                            padding: sides,
                                            child: _Question(message.text),
                                          )
                                        : _Answer(
                                            sides: sides,
                                            answer: message,
                                            showDisclaimer:
                                                position == disclaimerPosition,
                                            answersFollowUps: answersFollowUps,
                                            onOpenLink: (url) =>
                                                _confirmAndOpenLink(
                                                  context,
                                                  url,
                                                ),
                                            onRegenerate:
                                                unavailable == null &&
                                                    position ==
                                                        messages.length - 1 &&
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
                        child: AppSpringBuilder(
                          // Following may pause on a nudge up; the button
                          // waits until the end is actually out of reach.
                          target: _anchor.showJumpToLatest ? 1 : 0,
                          // Going, it must not bounce back into sight.
                          spring: _anchor.showJumpToLatest
                              ? AppMotionTokens.fastSpatial
                              : AppMotionTokens.fastEffects,
                          builder: (context, scale) =>
                              scale <= 0 && !_anchor.showJumpToLatest
                              ? const SizedBox.shrink()
                              : Transform.scale(
                                  scale: scale,
                                  child: AppIconButton.tonal(
                                    icon: Icons.arrow_downward,
                                    tooltip: l10n.chatJumpToLatest,
                                    onPressed: _jumpToLatest,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
          ),
          if (widget.aboveField case final aboveField?)
            // As wide as the field and its side room, so on a wide screen
            // the chips start in line with the field.
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth:
                      AppBreakpoints.readingWidth + 2 * AppSpacingTokens.md,
                ),
                child: aboveField,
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
                  child: unavailable != null
                      ? Text(
                          unavailable,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        )
                      : AppMessageField(
                          hint: l10n.chatInputHint,
                          sendTooltip: l10n.chatSend,
                          stopTooltip: l10n.chatStop,
                          busy: conversation.isAnswering,
                          onSend: controller.ask,
                          onStop: controller.stop,
                          maxLength: maxQuestionLength,
                          tooLongText: (length) => l10n.chatQuestionTooLong(
                            length,
                            maxQuestionLength ?? length,
                          ),
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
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
            // The primary container, with the corner towards the sender
            // tucked in like a speech bubble.
            decoration: BoxDecoration(
              color: colors.primaryContainer,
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
                  ?.copyWith(color: colors.onPrimaryContainer),
            ),
          ),
        ),
      ),
    );
  }
}

/// An answer of the Instance, as plain text on the surface across the
/// reading width under a small AI mark: progress line, text with markers,
/// its state, its actions and the Sources it cites.
class _Answer extends StatelessWidget {
  const _Answer({
    required this.sides,
    required this.answer,
    this.showDisclaimer = false,
    this.answersFollowUps = true,
    required this.onOpenLink,
    required this.onRegenerate,
  });

  /// The conversation's side padding: around the answer, and inside the
  /// Sources row, which scrolls across the whole width.
  final EdgeInsets sides;

  final ChatMessage answer;

  /// Whether the AI disclaimer closes this answer, under its Sources.
  final bool showDisclaimer;

  /// See [ChatDisclaimer.answersFollowUps].
  final bool answersFollowUps;

  /// Called when the user taps an `http`/`https` link in the answer.
  final ValueChanged<Uri> onOpenLink;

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
            AppPulsingDots(label: l10n.chatThinking),
            if (progress != null) ...[
              const SizedBox(width: AppSpacingTokens.sm),
              Flexible(
                child: Text(chatStatusText(l10n, progress), style: muted),
              ),
            ],
          ],
        ),
      if (answer.text.isNotEmpty)
        ChatAnswerText(
          text: answer.text,
          sources: answer.sources,
          onOpenSource: (source) => showSourcePreview(context, source),
          onOpenLink: onOpenLink,
        ),
      if (streaming && !waiting) ...[
        const SizedBox(height: AppSpacingTokens.xs),
        AppPulsingDots(label: l10n.chatAnswerArriving, count: 1),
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
          Padding(
            padding: sides,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The only mark of an answer: no frame, no name.
                const AppAiMark(size: AppSizeTokens.icon),
                const SizedBox(height: AppSpacingTokens.sm),
                ...body,
                if (failed)
                  _AnswerFailure(
                    text: chatFailureText(l10n, answer.failure),
                    onTryAgain: onRegenerate,
                  ),
                // A failed answer is only asked again, by its Try again.
                if (!streaming && !failed)
                  ChatAnswerActions(
                    text: answer.text.isNotEmpty ? answer.text : null,
                    sources: answer.sources,
                    onRegenerate: onRegenerate,
                  ),
              ],
            ),
          ),
          if (answer.sources.isNotEmpty)
            ChatSourceChips(answer.sources, padding: sides),
          if (showDisclaimer)
            Padding(
              padding: sides,
              child: ChatDisclaimer(answersFollowUps: answersFollowUps),
            ),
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
