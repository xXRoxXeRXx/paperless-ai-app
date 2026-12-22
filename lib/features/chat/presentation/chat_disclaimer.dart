import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/chat_message.dart';
import '../data/chat_repository.dart' show ChatRole;

/// The position of the answer the AI disclaimer goes under: the latest
/// answer with text that has ended, whether in full or stopped by the
/// user. An answer still arriving or one that failed does not take it
/// over, so it stays under the answer before. Null when no answer
/// qualifies.
int? chatDisclaimerPosition(List<ChatMessage> messages) {
  for (var position = messages.length - 1; position >= 0; position--) {
    final message = messages[position];
    if (message.role == ChatRole.assistant &&
        message.text.isNotEmpty &&
        (message.state == AnswerState.complete ||
            message.state == AnswerState.stopped)) {
      return position;
    }
  }
  return null;
}

/// A quiet line saying that the answer above was written by an AI and may
/// be wrong, and, unless the Instance [answersFollowUps], that the next
/// question stands alone.
class ChatDisclaimer extends StatelessWidget {
  const ChatDisclaimer({super.key, this.answersFollowUps = true});

  final bool answersFollowUps;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacingTokens.sm),
      child: Text(
        [
          l10n.chatAiDisclaimer,
          if (!answersFollowUps) l10n.chatQuestionsStandAlone,
        ].join('\n'),
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
