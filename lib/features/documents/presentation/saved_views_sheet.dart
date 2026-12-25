import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/connection/account_work.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_menu_button.dart';
import '../../../core/widgets/app_sheet_layout.dart';
import '../../../core/widgets/app_snack_bar.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/saved_view.dart';
import 'saved_view_form_sheet.dart';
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
/// open disabled with the reason. A view the user may change ends in an
/// action menu: Rename, and Delete after confirming.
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
    final rights =
        ref.watch(capabilitiesProvider).current?.savedViewRights ??
        SavedViewRights.none;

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
      children: [
        // No section heading brings its space: the rows keep it themselves.
        const SizedBox(height: AppSpacingTokens.md),
        ...appListSegments([
          for (final view in views)
            AppListItem(
              key: ValueKey('saved-view-${view.id}'),
              title: view.name,
              subtitle: supporting(view),
              leading: AppListLeading.icon(
                view.pinned ? Icons.push_pin_outlined : Icons.bookmark_outline,
                semanticLabel: view.pinned ? l10n.savedViewPinned : null,
              ),
              trailing: _actions(context, ref, view, rights),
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
      ],
    );
  }

  /// The action menu of [view]; null when the user may not change it.
  static AppListTrailing? _actions(
    BuildContext context,
    WidgetRef ref,
    SavedView view,
    SavedViewRights rights,
  ) {
    if (!view.canChange || !(rights.change || rights.delete)) return null;
    final l10n = AppLocalizations.of(context);
    return AppListTrailing.widget(
      AppActionMenuButton<_ViewAction>(
        tooltip: l10n.savedViewActions,
        options: [
          if (rights.change)
            AppMenuOption(
              value: _ViewAction.rename,
              label: l10n.savedViewRename,
              icon: Icons.edit_outlined,
            ),
          if (rights.delete)
            AppMenuOption(
              value: _ViewAction.delete,
              label: l10n.savedViewDelete,
              icon: Icons.delete_outline,
            ),
        ],
        onSelected: (action) => switch (action) {
          _ViewAction.rename => showRenameViewSheet(context, view),
          _ViewAction.delete => _delete(context, ref, view),
        },
      ),
    );
  }

  static Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    SavedView view,
  ) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final actions = ref.read(savedViewActionsProvider);
    final confirmed = await showAppConfirmDialog(
      context,
      title: l10n.savedViewDeleteTitle,
      body: l10n.savedViewDeleteBody(view.name),
      confirmLabel: l10n.savedViewDelete,
      icon: Icons.delete_outline,
    );
    if (!confirmed) return;
    String message;
    try {
      await actions.delete(view);
      message = l10n.savedViewDeleted(view.name);
    } on AccountChanged {
      return;
    } catch (error) {
      message = l10n.savedViewDeleteFailed(view.name, errorText(l10n, error));
    }
    showAppSnackBar(messenger, message);
  }
}

enum _ViewAction { rename, delete }
