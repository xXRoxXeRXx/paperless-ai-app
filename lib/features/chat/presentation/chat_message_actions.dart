import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_messenger.dart';
import '../../../core/share/share_service.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../l10n/generated/app_localizations.dart';

/// The subtle row of actions under an ended answer: copy it and share it
/// when there is [text] to hand on and, on the latest answer, ask for it
/// again.
class ChatAnswerActions extends ConsumerWidget {
  const ChatAnswerActions({
    super.key,
    required this.text,
    required this.onRegenerate,
  });

  /// The answer text, as the Instance sent it; null hides Copy and Share.
  final String? text;

  /// Asks the question again in place of this answer; null hides the
  /// action.
  final VoidCallback? onRegenerate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final text = this.text;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (text != null) ...[
          AppIconButton.compact(
            icon: Icons.copy_outlined,
            tooltip: l10n.chatCopyAnswer,
            onPressed: () =>
                _copyChatText(ref, text, (l10n) => l10n.chatAnswerCopied),
          ),
          AppIconButton.compact(
            icon: Icons.share_outlined,
            tooltip: l10n.chatShareAnswer,
            onPressed: () => ref.read(shareServiceProvider).shareText(text),
          ),
        ],
        if (onRegenerate != null)
          AppIconButton.compact(
            icon: Icons.refresh,
            tooltip: l10n.chatRegenerate,
            onPressed: onRegenerate,
          ),
      ],
    );
  }
}

/// A question of the user that a long press copies.
class ChatCopyableQuestion extends ConsumerWidget {
  const ChatCopyableQuestion({
    super.key,
    required this.text,
    required this.child,
  });

  /// The question text.
  final String text;

  /// The question as shown.
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Semantics(
      onLongPressHint: l10n.chatCopyQuestion,
      child: GestureDetector(
        onLongPress: () =>
            _copyChatText(ref, text, (l10n) => l10n.chatQuestionCopied),
        child: child,
      ),
    );
  }
}

/// Puts [text] on the system clipboard and confirms it with [confirmation].
Future<void> _copyChatText(
  WidgetRef ref,
  String text,
  String Function(AppLocalizations l10n) confirmation,
) async {
  // Read before the wait: the widget behind [ref] may be gone by then.
  final messenger = ref.read(appMessengerProvider);
  await Clipboard.setData(ClipboardData(text: text));
  messenger.show(confirmation);
}
