import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/pinned_documents/pinned_documents_store.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../documents/presentation/document_thumbnail.dart';
import '../../documents/presentation/pinned_documents_controller.dart';

/// Compact horizontal quick-access strip of pinned Documents on the Overview.
/// Hidden when no Documents are pinned for the active Account.
class PinnedDocuments extends ConsumerWidget {
  const PinnedDocuments({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pinned = ref.watch(pinnedDocumentsProvider).value;
    if (pinned == null || pinned.isEmpty) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(
            top: AppSpacingTokens.lg,
            bottom: AppSpacingTokens.sm,
          ),
          child: Text(l10n.homePinnedDocuments, style: textTheme.titleLarge),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < pinned.length; i++) ...[
                if (i > 0) const SizedBox(width: AppCardTokens.gridSpacing),
                _PinnedDocumentCard(entry: pinned[i]),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _PinnedDocumentCard extends ConsumerWidget {
  const _PinnedDocumentCard({required this.entry});

  final PinnedDocument entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return SizedBox(
      width: AppCardTokens.pinnedCardWidth,
      child: AppCard(
        onTap: () => context.push(AppRoutes.documentDetail(entry.documentId)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
              aspectRatio: AppCardTokens.mediaAspectRatio,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  DocumentThumbnail.cardMedia(entry.documentId),
                  PositionedDirectional(
                    // The 48dp touch target already insets the small circle.
                    top: 0,
                    end: 0,
                    child: AppIconButton.badge(
                      tooltip: l10n.pinnedUnpinAction,
                      icon: Icons.push_pin,
                      onPressed: () => ref
                          .read(pinnedDocumentsProvider.notifier)
                          .unpin(entry.documentId),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppCardTokens.contentPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    entry.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                  if (entry.correspondent case final correspondent?) ...[
                    const SizedBox(height: AppSpacingTokens.xs),
                    Text(
                      correspondent,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
