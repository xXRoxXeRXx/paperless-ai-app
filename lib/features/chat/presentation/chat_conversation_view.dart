import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_message_field.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../documents/presentation/document_row.dart';
import '../../documents/presentation/snippet_text.dart';
import '../data/chat_event.dart';
import 'chat_answer_text.dart';
import 'chat_controller.dart';

/// A whole conversation: the messages, newest at the bottom, and the
/// question field with its send and stop button. Works for any
/// [ChatController], so Archive Chat and Document Chat share it.
class ChatConversationView extends ConsumerWidget {
  const ChatConversationView({
    super.key,
    required this.chat,
    required this.emptyTitle,
    required this.emptyMessage,
  });

  /// The conversation to show and drive.
  final NotifierProvider<ChatController, ChatConversation> chat;

  /// Shown before the first question.
  final String emptyTitle;
  final String emptyMessage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final conversation = ref.watch(chat);
    final controller = ref.read(chat.notifier);
    final messages = conversation.messages;

    return Column(
      children: [
        Expanded(
          child: messages.isEmpty
              ? AppStateView(
                  icon: Icons.forum_outlined,
                  title: emptyTitle,
                  message: emptyMessage,
                )
              // Reversed, so the newest message sits at the bottom and the
              // list follows a growing answer.
              : ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(AppSpacingTokens.md),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final position = messages.length - 1 - index;
                    final message = messages[position];
                    return message.role == ChatRole.user
                        ? _Question(message.text)
                        : _Answer(
                            answer: message,
                            onRetry:
                                position == messages.length - 1 &&
                                    conversation.canRetry
                                ? controller.retry
                                : null,
                          );
                  },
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
      ],
    );
  }
}

/// A question of the user, as a bubble on the right.
class _Question extends StatelessWidget {
  const _Question(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.8,
        ),
        margin: const EdgeInsets.symmetric(vertical: AppSpacingTokens.sm),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacingTokens.md,
          vertical: AppSpacingTokens.sm + 2,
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
    );
  }
}

/// An answer of the Instance: progress line, text with markers, its state
/// and the Sources it cites.
class _Answer extends StatelessWidget {
  const _Answer({required this.answer, required this.onRetry});

  final ChatMessage answer;

  /// Asks the question again; null when this answer cannot be retried.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final progress = answer.progress;
    final waiting =
        answer.state == AnswerState.streaming && answer.text.isEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacingTokens.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (waiting)
            Row(
              children: [
                const SizedBox.square(
                  dimension: AppSpacingTokens.md,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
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
          if (answer.state == AnswerState.stopped) ...[
            const SizedBox(height: AppSpacingTokens.xs),
            Text(l10n.chatStopped, style: muted),
          ],
          if (answer.state == AnswerState.failed) ...[
            const SizedBox(height: AppSpacingTokens.sm),
            _Failure(failure: answer.failure, onRetry: onRetry),
          ],
          if (answer.sources.isNotEmpty) _Sources(answer.sources),
        ],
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
              label: l10n.documentsTryAgain,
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
