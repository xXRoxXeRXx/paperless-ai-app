import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_sheet_layout.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/saved_view.dart';
import 'saved_views_controller.dart';

/// Opens the Saved Views above the Document list. Shown only while the
/// Instance has at least one the user may read.
class SavedViewsButton extends ConsumerWidget {
  const SavedViewsButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final views = ref.watch(savedViewsProvider).value ?? const [];
    if (views.isEmpty) return const SizedBox.shrink();
    return AppIconButton(
      icon: Icons.bookmarks_outlined,
      tooltip: AppLocalizations.of(context).savedViews,
      onPressed: () => showSavedViewsSheet(context),
    );
  }
}

/// The Saved Views sheet: tapping a view closes it and shows the view in
/// the Document list.
Future<void> showSavedViewsSheet(BuildContext context) => showAppBottomSheet(
  context,
  initialSize: 0.6,
  builder: (context, scroll) => SavedViewsSheet(scroll: scroll),
);

/// The Saved Views as one group: pinned ones first, the open one selected,
/// "Shared" under a view shared with a Library, and a view the app cannot
/// open disabled with the reason.
class SavedViewsSheet extends ConsumerWidget {
  const SavedViewsSheet({super.key, this.scroll});

  /// The sheet's scroll controller, so dragging the rows also drags the
  /// sheet.
  final ScrollController? scroll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final views = ref.watch(savedViewsProvider).value ?? const [];
    final open = ref.watch(openSavedViewProvider);

    String? supporting(SavedView view) {
      final lines = [
        if (view.shared) l10n.savedViewShared,
        if (!view.canOpen) l10n.savedViewUnsupported,
      ];
      return lines.isEmpty ? null : lines.join(' · ');
    }

    return AppSheetLayout(
      title: l10n.savedViews,
      scroll: scroll,
      children: appListSegments([
        for (final view in views)
          AppListItem(
            key: ValueKey('saved-view-${view.id}'),
            title: view.name,
            subtitle: supporting(view),
            leading: AppListLeading.widget(
              Icon(
                view.pinned ? Icons.push_pin_outlined : Icons.bookmark_outline,
                semanticLabel: view.pinned ? l10n.savedViewPinned : null,
              ),
            ),
            enabled: view.canOpen,
            selected: open?.id == view.id,
            onTap: view.canOpen
                ? () {
                    ref.read(openSavedViewProvider.notifier).open(view);
                    Navigator.of(context).pop();
                  }
                : null,
          ),
      ]),
    );
  }
}
