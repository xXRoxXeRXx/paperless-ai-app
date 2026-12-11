import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/clock/now.dart';
import '../../../core/connection/connection_value.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_text_placeholder.dart';
import '../data/document.dart';
import 'document_list_controller.dart';
import 'document_row.dart';
import 'document_thumbnail.dart';

/// One Document in a grid, as a Material 3 filled card: a full-bleed 4:3
/// preview at the top, followed by the title (up to two lines) and one
/// metadata line (correspondent and short created date). Opens the Document
/// on tap, beside or in place of the list.
class DocumentCard extends ConsumerWidget {
  const DocumentCard({
    super.key,
    required this.row,
    this.onTap,
    this.selectionMode = false,
    this.canSelect = false,
  });

  final DocumentRow row;

  /// What a tap does; null opens the Document beside or in place of the
  /// Document list (unless [selectionMode] is active).
  final VoidCallback? onTap;
  final bool selectionMode;
  final bool canSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final interaction = DocumentTileInteraction.watch(
      ref,
      id: row.id,
      selectionMode: selectionMode,
      canSelect: canSelect,
      onTap: onTap,
    );
    final metadata = ref.watch(documentMetadataProvider).currentValue;
    final correspondent = row.correspondentId == null
        ? null
        : metadata?.correspondentName(
            row.correspondentId!,
            libraryId: row.libraryId,
          );
    final correspondentPending =
        row.correspondentId != null && ref.watch(documentNamesPendingProvider);
    final now = ref.watch(nowProvider)();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selected = interaction.selected;
    final disabled = !interaction.enabled;
    final meta = [
      ?correspondent,
      if (row.created != null) documentShortDate(context, row.created!, now),
    ].join(' · ');

    Widget content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: AppCardTokens.mediaAspectRatio,
          child: Stack(
            fit: StackFit.expand,
            children: [
              DocumentThumbnail.cardMedia(row.id),
              if (selectionMode && canSelect)
                PositionedDirectional(
                  top: AppSpacingTokens.sm,
                  end: AppSpacingTokens.sm,
                  child: _CardSelectionBadge(
                    selected: interaction.isMultiSelected,
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(AppCardTokens.contentPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  row.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: selected
                        ? colors.onSecondaryContainer
                        : colors.onSurface,
                  ),
                ),
                if (correspondentPending)
                  AppTextPlaceholder(style: theme.textTheme.bodySmall)
                else if (meta.isNotEmpty)
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: selected
                          ? colors.onSecondaryContainer
                          : colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );

    if (disabled) {
      content = Opacity(
        opacity: AppOpacityTokens.disabledContent,
        child: content,
      );
    }

    return AppCard(
      selected: selected,
      onTap: interaction.onTap,
      onLongPress: interaction.onLongPress,
      child: content,
    );
  }
}

class _CardSelectionBadge extends StatelessWidget {
  const _CardSelectionBadge({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: AppSizeTokens.icon,
      height: AppSizeTokens.icon,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? colors.primary : colors.surface,
        border: selected
            ? null
            : Border.all(
                color: colors.outline,
                width: AppSizeTokens.selectionOutline,
              ),
      ),
      child: selected
          ? Icon(
              Icons.check,
              size: AppSizeTokens.iconSmall,
              color: colors.onPrimary,
            )
          : null,
    );
  }
}
