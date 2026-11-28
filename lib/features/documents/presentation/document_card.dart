import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/clock/now.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_card.dart';
import '../data/document.dart';
import 'document_list_controller.dart';
import 'document_row.dart';
import 'document_selection.dart';
import 'document_thumbnail.dart';

/// One Document in a grid, as a Material 3 filled card: a full-bleed 4:3
/// preview at the top, followed by the title (up to two lines) and one
/// metadata line (correspondent and short created date). Opens the Document
/// on tap, beside or in place of the list.
class DocumentCard extends ConsumerWidget {
  const DocumentCard({
    super.key,
    required this.id,
    required this.title,
    this.created,
    this.correspondent,
    this.onTap,
  });

  final int id;
  final String title;
  final DateTime? created;
  final String? correspondent;

  /// What a tap does; null opens the Document beside or in place of the
  /// Document list.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = ref.watch(documentIsOpen(id));
    final now = ref.watch(nowProvider)();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final meta = [
      ?correspondent,
      if (created != null) documentShortDate(context, created!, now),
    ].join(' · ');

    return AppCard(
      selected: open,
      onTap:
          onTap ?? () => ref.read(documentSelectionProvider.notifier).open(id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: AppCardTokens.mediaAspectRatio,
            child: DocumentThumbnail.cardMedia(id),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(AppCardTokens.contentPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: open
                          ? colors.onPrimaryContainer
                          : colors.onSurface,
                    ),
                  ),
                  if (meta.isNotEmpty)
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: open
                            ? colors.onPrimaryContainer
                            : colors.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One card of the Document grid, its correspondent looked up in the metadata.
class DocumentCardTile extends ConsumerWidget {
  const DocumentCardTile({super.key, required this.row, this.onTap});

  final DocumentRow row;

  /// What a tap does; null opens the Document beside or in place of the
  /// Document list.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final metadata = ref.watch(documentMetadataProvider).value;
    final correspondent = row.correspondentId == null
        ? null
        : metadata?.correspondentName(
            row.correspondentId!,
            libraryId: row.libraryId,
          );
    return DocumentCard(
      id: row.id,
      title: row.title,
      created: row.created,
      correspondent: correspondent,
      onTap: onTap,
    );
  }
}
