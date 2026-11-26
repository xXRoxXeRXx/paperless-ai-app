import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_messenger.dart';
import '../../../core/share/share_service.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../l10n/generated/app_localizations.dart';

/// The subtle row of actions under an answer: copy it or share it.
class ChatAnswerActions extends ConsumerWidget {
  const ChatAnswerActions({super.key, required this.text});

  /// The answer text, as the Instance sent it.
  final String text;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppIconButton(
          icon: Icons.copy_outlined,
          tooltip: l10n.chatCopyAnswer,
          onPressed: () =>
              copyChatText(ref, text, (l10n) => l10n.chatAnswerCopied),
        ),
        AppIconButton(
          icon: Icons.share_outlined,
          tooltip: l10n.chatShareAnswer,
          onPressed: () => ref.read(shareServiceProvider).shareText(text),
        ),
      ],
    );
  }
}

/// Puts [text] on the system clipboard and confirms it with [confirmation].
Future<void> copyChatText(
  WidgetRef ref,
  String text,
  String Function(AppLocalizations l10n) confirmation,
) async {
  await Clipboard.setData(ClipboardData(text: text));
  ref.read(appMessengerProvider).show(confirmation);
}
