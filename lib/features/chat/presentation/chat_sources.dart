import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_action_chip.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_scroll_edge_fade.dart';
import '../../../core/widgets/app_selectable_area.dart';
import '../../../core/widgets/date_format.dart';
import '../../../core/widgets/snippet_text.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../documents/data/document_passage.dart';
import '../data/chat_event.dart';
import 'chat_answer_text.dart';

/// Opens the Document of [source] on top of the conversation, passing its
/// page and passage so a PDF opens at the cited location, and going back
/// returns to the same place in the conversation.
void openSource(BuildContext context, ChatSource source) {
  final passage = DocumentPassage(
    page: source.page,
    snippet: source.snippet.trim().isEmpty ? null : source.snippet,
  );
  context.push(
    AppRoutes.documentDetail(source.documentId),
    extra: passage.isEmpty ? null : passage,
  );
}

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

/// The Sources under an answer: one line of small chips, each with its
/// number and title, that scrolls sideways across the whole width. An edge
/// fades where more chips lie beyond it, so every Source the answer cites
/// can be found. Tapping one previews it (see [showSourcePreview]), or opens
/// its Document when there is nothing to preview (Paperless-ngx).
class ChatSourceChips extends StatelessWidget {
  const ChatSourceChips(
    this.sources, {
    super.key,
    this.padding = EdgeInsets.zero,
  });

  final List<ChatSource> sources;

  /// Inside the scrolling line, so the first chip starts in line with the
  /// text around it: the conversation's side gutter.
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacingTokens.sm),
      child: AppScrollEdgeFade(
        builder: (context, controller) => SingleChildScrollView(
          controller: controller,
          scrollDirection: Axis.horizontal,
          padding: padding,
          child: Row(
            spacing: AppSpacingTokens.sm,
            children: [
              for (final source in sources)
                // One button for screen readers, saying what a tap does.
                MergeSemantics(
                  child: Semantics(
                    button: true,
                    onTapHint: source.hasPreview
                        ? l10n.chatSourcePreview
                        : l10n.chatSourceOpenDocument,
                    child: AppActionChip(
                      leading: SourceNumberBadge(source.number),
                      label: source.title,
                      onPressed: () => source.hasPreview
                          ? showSourcePreview(context, source)
                          : openSource(context, source),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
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
          AppSelectableArea(child: SnippetText(source.snippet, maxLines: null)),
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
