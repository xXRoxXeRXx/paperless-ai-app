import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_button.dart';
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

/// Shows [source] in a sheet over the conversation: its title,
/// correspondent, date and whole passage, so the user can check the
/// evidence first. Its button opens the Document.
Future<void> showSourcePreview(BuildContext context, ChatSource source) =>
    showAppBottomSheet(
      context,
      initialSize: 0.5,
      builder: (sheetContext, scroll) => SourcePreview(
        source: source,
        scroll: scroll,
        onOpenDocument: () {
          Navigator.of(sheetContext).pop();
          openSource(context, source);
        },
      ),
    );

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

  final ChatSource source;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = context.ink;
    final line = _sourceLine(context, source);
    return SizedBox(
      width: AppSizeTokens.stripCardWidth,
      // One button for screen readers, saying what a tap does.
      child: MergeSemantics(
        child: Semantics(
          button: true,
          onTapHint: AppLocalizations.of(context).chatSourceOpenDocument,
          child: _card(context, theme, ink, line),
        ),
      ),
    );
  }

  Widget _card(
    BuildContext context,
    ThemeData theme,
    AppInk ink,
    String? line,
  ) => AppCard(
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
              const SizedBox(width: AppSpacingTokens.xs),
              // Shows at a glance that the card opens the Document.
              Icon(
                Icons.arrow_outward,
                size: AppSizeTokens.iconSmall,
                color: ink.accentText,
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
  );
}

/// The content of the Source preview sheet.
class SourcePreview extends StatelessWidget {
  const SourcePreview({
    super.key,
    required this.source,
    required this.onOpenDocument,
    this.scroll,
  });

  final ChatSource source;
  final VoidCallback onOpenDocument;
  final ScrollController? scroll;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final correspondent = source.correspondent;
    final created = source.created;
    return ListView(
      controller: scroll,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacingTokens.lg),
      children: [
        Row(
          children: [
            SourceNumberBadge(source.number),
            const SizedBox(width: AppSpacingTokens.sm),
            Expanded(
              child: Text(source.title, style: theme.textTheme.titleLarge),
            ),
          ],
        ),
        if (correspondent != null) ...[
          const SizedBox(height: AppSpacingTokens.sm),
          Text(correspondent, style: muted),
        ],
        if (created != null) ...[
          const SizedBox(height: AppSpacingTokens.xs),
          Text(documentDateLine(context, created, null), style: muted),
        ],
        if (source.snippet.isNotEmpty) ...[
          const SizedBox(height: AppSpacingTokens.md),
          SelectionArea(child: SnippetText(source.snippet, maxLines: null)),
        ],
        const SizedBox(height: AppSpacingTokens.lg),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppButton(
            label: l10n.chatSourceOpenDocument,
            icon: Icons.open_in_new,
            onPressed: onOpenDocument,
          ),
        ),
        const SizedBox(height: AppSpacingTokens.md),
      ],
    );
  }
}
