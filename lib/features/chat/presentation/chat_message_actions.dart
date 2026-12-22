import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_messenger.dart';
import '../../../core/share/share_service.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_tap_target.dart';
import '../../../core/widgets/markdown_plain_text.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/chat_event.dart';

/// Formats a chat answer for Copy or Share: its Markdown as plain text
/// (see [markdownToPlainText]), keeping inline `[n]` markers, and, when
/// [sources] is non-empty, a localised Sources footnote list after it with
/// each Source's title, correspondent and date.
String formatChatAnswerForExport(
  BuildContext context,
  String markdown,
  List<ChatSource> sources,
) {
  final text = markdownToPlainText(markdown);
  if (sources.isEmpty) return text;
  final l10n = AppLocalizations.of(context);
  final locale = Localizations.localeOf(context).toLanguageTag();
  final dateFormat = DateFormat.yMMMd(locale);
  final lines = [
    for (final source in sources) _formatSourceFootnote(source, dateFormat),
  ];
  return '$text\n\n${l10n.chatSourcesHeading}\n${lines.join('\n')}';
}

String _formatSourceFootnote(ChatSource source, DateFormat dateFormat) {
  final parts = [
    if (source.title.isNotEmpty) source.title,
    if (source.correspondent case final String c when c.isNotEmpty) c,
    if (source.created case final DateTime d) dateFormat.format(d),
  ];
  // A number the text does not cite would credit a `[1]` in it to the wrong
  // Document.
  final marker = source.citedInText ? '[${source.number}]' : '•';
  return parts.isEmpty ? marker : '$marker ${parts.join(' · ')}';
}

/// The subtle row of actions under an ended answer: copy it and share it
/// when there is [text] to hand on and, on the latest answer, ask for it
/// again.
class ChatAnswerActions extends ConsumerWidget {
  const ChatAnswerActions({
    super.key,
    required this.text,
    this.sources = const [],
    required this.onRegenerate,
  });

  /// The answer text, as the Instance sent it; null hides Copy and Share.
  final String? text;

  /// The Sources cited by this answer, appended as footnotes on Copy/Share.
  final List<ChatSource> sources;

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
            onPressed: () => _copyChatText(
              ref,
              formatChatAnswerForExport(context, text, sources),
              (l10n) => l10n.chatAnswerCopied,
            ),
          ),
          AppIconButton.compact(
            icon: Icons.share_outlined,
            tooltip: l10n.chatShareAnswer,
            onPressed: () => ref
                .read(shareServiceProvider)
                .shareText(formatChatAnswerForExport(context, text, sources)),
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
      child: AppTapTarget(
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
