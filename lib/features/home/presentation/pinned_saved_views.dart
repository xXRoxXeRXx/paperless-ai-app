import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_action_chip.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../documents/data/saved_view.dart';
import '../../documents/presentation/document_selection.dart';
import '../../documents/presentation/saved_views_controller.dart';

/// The Saved Views in the navigation (Paperless-AI) or the sidebar
/// (Paperless-ngx), as they open in the app.
List<SavedView> pinnedSavedViews(List<SavedView> views) => [
  for (final view in views)
    if (view.pinned && view.canOpen) view,
];

/// The Saved Views in the navigation as chips on the Overview, as the web
/// interface lists them in its navigation; tapping one opens its Documents
/// in the Documents tab. Hidden when there is none.
class PinnedSavedViews extends ConsumerWidget {
  const PinnedSavedViews({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final views = pinnedSavedViews(
      ref.watch(savedViewsProvider).value ?? const [],
    );
    if (views.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(
            top: AppSpacingTokens.lg,
            bottom: AppSpacingTokens.sm,
          ),
          child: Semantics(
            header: true,
            child: Text(
              l10n.savedViews,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
        ),
        Wrap(
          spacing: AppSpacingTokens.sm,
          runSpacing: AppSpacingTokens.sm,
          children: [
            for (final view in views)
              AppActionChip(
                key: ValueKey('overview-saved-view-${view.id}'),
                label: view.name,
                leading: const Icon(
                  Icons.bookmark_outline,
                  size: AppSizeTokens.iconSmall,
                ),
                onPressed: () {
                  ref.read(openSavedViewProvider.notifier).open(view);
                  ref.read(documentSelectionProvider.notifier).close();
                  context.go(AppRoutes.documents);
                },
              ),
          ],
        ),
      ],
    );
  }
}
