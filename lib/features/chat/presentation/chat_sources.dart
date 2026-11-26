import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_card.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../documents/presentation/document_row.dart';
import '../../documents/presentation/snippet_text.dart';
import '../data/chat_event.dart';
import 'chat_answer_text.dart';

/// Opens the Document of [source] on top of the conversation, so going
/// back returns to the same place in it.
void openSource(BuildContext context, ChatSource source) =>
    context.push(AppRoutes.documentDetail(source.documentId));

/// The date and correspondent of [source] on one line; null when it has
/// neither.
String? _sourceLine(BuildContext context, ChatSource source) {
  final line = documentDateLine(context, source.created, source.correspondent);
  return line.isEmpty ? null : line;
}

/// The Sources under an answer: a row of compact cards that scrolls
/// sideways, so many Sources do not push the conversation apart. Tapping
/// a card opens its Document.
class ChatSourceStrip extends StatelessWidget {
  const ChatSourceStrip(this.sources, {super.key});

  final List<ChatSource> sources;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpacingTokens.md),
        Text(l10n.chatSources, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: AppSpacingTokens.xs),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final source in sources) _SourceCard(source)],
            ),
          ),
        ),
      ],
    );
  }
}

/// One Source in the strip: its number, title, date and correspondent,
/// and the start of its passage.
class _SourceCard extends StatelessWidget {
  const _SourceCard(this.source);

  static const _width = 240.0;

  final ChatSource source;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final line = _sourceLine(context, source);
    return SizedBox(
      width: _width,
      child: AppCard(
        padded: false,
        onTap: () => openSource(context, source),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacingTokens.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SourceNumberBadge(source.number),
                  const SizedBox(width: AppSpacingTokens.xs),
                  Expanded(
                    child: Text(
                      source.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                ],
              ),
              if (line != null) ...[
                const SizedBox(height: AppSpacingTokens.xs),
                Text(
                  line,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (source.snippet.isNotEmpty) ...[
                const SizedBox(height: AppSpacingTokens.xs),
                SnippetText(source.snippet, maxLines: 2),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
