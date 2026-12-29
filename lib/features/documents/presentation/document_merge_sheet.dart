import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_outlined_text_field.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_sheet_layout.dart';
import '../../../core/widgets/app_snack_bar.dart';
import '../../../core/widgets/app_switch_list_item.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/document.dart';
import 'document_list_controller.dart';
import 'document_merge_controller.dart';
import 'document_multiselect.dart';

/// What the merge sheet asks for: the Documents in their order, the title
/// (null keeps the first one's) and whether the originals go to the Trash.
typedef MergeRequest = ({List<int> ids, String? title, bool deleteOriginals});

/// The Merge action of the Document list's multiselect app bar: merges the
/// selected PDFs into one new Document. Hidden where the Instance cannot
/// merge; disabled with fewer than two selected. Selected Documents that
/// cannot be merged (not PDFs, several Libraries) are told on tap.
class DocumentMergeButton extends ConsumerWidget {
  const DocumentMergeButton({super.key});

  /// The selected rows among those loaded, in list order.
  static List<DocumentRow> _selectedRows(WidgetRef ref) {
    final selected = ref.read(documentMultiselectProvider).selectedIds;
    return [
      for (final row in ref.read(documentListProvider).value?.items ?? [])
        if (selected.contains(row.id)) row,
    ];
  }

  Future<void> _merge(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final caps = ref.read(capabilitiesProvider).current;
    if (caps == null) return;
    final rows = _selectedRows(ref);
    // A selected Document the list no longer holds would be left out.
    if (rows.length != ref.read(documentMultiselectProvider).count) {
      showAppSnackBar(messenger, l10n.mergeSelectionNotLoaded);
      return;
    }
    final blocker = caps.mergeBlocker([
      for (final row in rows)
        (libraryId: row.libraryId, mimeType: row.mimeType),
    ]);
    if (blocker != null) {
      showAppSnackBar(messenger, mergeBlockerText(l10n, blocker));
      return;
    }
    final request = await showAppBottomSheet<MergeRequest>(
      context,
      builder: (context, scroll) => DocumentMergeSheet(
        documents: rows,
        scroll: scroll,
        takesTitle: caps.mergeTakesTitle,
        canTrash: caps.canTrashMergedOriginals([
          for (final row in rows)
            (libraryId: row.libraryId, userCanChange: row.userCanChange),
        ]),
      ),
    );
    if (request == null || !context.mounted) return;

    final container = ProviderScope.containerOf(context, listen: false);
    final account = ref.read(activeAccountIdProvider);
    final location = router.state.matchedLocation;
    final outcome = await ref
        .read(documentMergeProvider(account).notifier)
        .merge(
          request.ids,
          title: request.title,
          deleteOriginals: request.deleteOriginals,
        );
    // Says nothing about these Documents, and opens none, in another
    // Account.
    if (container.read(activeAccountIdProvider) != account) return;
    // The user may have ended the selection or gone elsewhere while the
    // Instance merged: the merged Document then opens only when asked.
    final stillHere =
        context.mounted && router.state.matchedLocation == location;
    if (outcome is! MergeFailed && context.mounted) {
      ref.read(documentMultiselectProvider.notifier).clear();
    }
    final message = switch (outcome) {
      MergeDone() => l10n.mergeDone,
      MergeProcessing() => l10n.mergeProcessing,
      MergeUnknown() => l10n.mergeOutcomeUnknown,
      MergeFailed(:final error) => mergeErrorText(l10n, error),
    };
    if (messenger.mounted) {
      showAppSnackBar(
        messenger,
        message,
        waitForCurrent: !stillHere,
        action: switch (outcome) {
          MergeDone(:final documentId) when !stillHere => SnackBarAction(
            label: l10n.mergeOpen,
            onPressed: () {
              // The same id is another Document in another Account.
              if (container.read(activeAccountIdProvider) != account) return;
              router.push(AppRoutes.documentDetail(documentId));
            },
          ),
          _ => null,
        },
      );
    }
    if (outcome case MergeDone(:final documentId) when stillHere) {
      router.push(AppRoutes.documentDetail(documentId));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final caps = ref.watch(capabilitiesProvider).current;
    if (!(caps?.canMergeDocuments ?? false)) return const SizedBox.shrink();
    final multiselect = ref.watch(documentMultiselectProvider);
    final merging = ref.watch(
      documentMergeProvider(ref.watch(activeAccountIdProvider)),
    );
    return AppIconButton(
      icon: Icons.merge,
      tooltip: l10n.mergeSelected,
      onPressed: multiselect.isBusy || merging || multiselect.count < 2
          ? null
          : () => _merge(context, ref),
    );
  }
}

/// Why [blocker] keeps the selected Documents from being merged.
String mergeBlockerText(AppLocalizations l10n, MergeBlocker blocker) =>
    switch (blocker) {
      MergeBlocker.tooFew => l10n.mergeTooFew,
      MergeBlocker.notPdf => l10n.mergeNotPdf,
      MergeBlocker.mixedLibraries => l10n.mergeMixedLibraries,
      MergeBlocker.notAllowed => l10n.mergeNotAllowed,
    };

/// What went wrong merging: a refusal reads as missing rights (Paperless-ngx
/// lets only the owner of all move them to the Trash).
String mergeErrorText(AppLocalizations l10n, Object error) => switch (error) {
  ForbiddenError() => l10n.mergeForbidden,
  _ => l10n.mergeFailedWithReason(errorText(l10n, error)),
};

/// Lists the Documents to merge in their order (drag to reorder; screen
/// readers get move actions), the title where the Instance takes one and
/// whether the originals go to the Trash. Pops with a [MergeRequest].
class DocumentMergeSheet extends StatefulWidget {
  const DocumentMergeSheet({
    super.key,
    required this.documents,
    required this.takesTitle,
    required this.canTrash,
    this.scroll,
  });

  final List<DocumentRow> documents;

  /// Whether the Instance names the merged Document as asked
  /// (Paperless-AI); Paperless-ngx names it itself.
  final bool takesTitle;

  /// Whether the originals may go to the Trash.
  final bool canTrash;

  final ScrollController? scroll;

  @override
  State<DocumentMergeSheet> createState() => _DocumentMergeSheetState();
}

class _DocumentMergeSheetState extends State<DocumentMergeSheet> {
  late final List<DocumentRow> _order = [...widget.documents];
  final _title = TextEditingController();
  bool _trash = false;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _reorder(int from, int to) {
    setState(() {
      final row = _order.removeAt(from);
      _order.insert(to, row);
    });
  }

  void _submit() {
    final title = _title.text.trim();
    Navigator.of(context).pop<MergeRequest>((
      ids: [for (final row in _order) row.id],
      title: widget.takesTitle && title.isNotEmpty ? title : null,
      deleteOriginals: widget.canTrash && _trash,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final inset = const EdgeInsets.symmetric(horizontal: AppSpacingTokens.md);
    return AppSheetLayout(
      title: l10n.mergeTitle(_order.length),
      scroll: widget.scroll,
      actions: [
        AppButton(
          label: l10n.mergeAction,
          icon: Icons.merge,
          onPressed: _submit,
        ),
        AppButton(
          label: l10n.cancel,
          style: AppButtonStyle.text,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      children: [
        Padding(
          padding: inset.copyWith(top: AppSpacingTokens.sm),
          child: Text(
            l10n.mergeBody,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(height: AppSpacingTokens.md),
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          onReorderItem: _reorder,
          children: [
            for (final (index, row) in _order.indexed)
              AppListItem(
                key: ValueKey(row.id),
                title: row.title,
                overline: l10n.mergePosition(index + 1),
                trailing: AppListTrailing.widget(
                  ReorderableDragStartListener(
                    index: index,
                    child: Tooltip(
                      message: l10n.mergeDragHandle,
                      child: const Padding(
                        padding: EdgeInsets.all(AppSpacingTokens.sm),
                        child: Icon(Icons.drag_handle),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (widget.takesTitle) ...[
          const SizedBox(height: AppSpacingTokens.md),
          Padding(
            padding: inset,
            child: AppOutlinedTextField(
              controller: _title,
              label: l10n.mergeTitleField,
              hint: _order.first.title,
              helper: l10n.mergeTitleHelper,
              textInputAction: TextInputAction.done,
            ),
          ),
        ],
        if (widget.canTrash) ...[
          const SizedBox(height: AppSpacingTokens.md),
          AppSegmentedList(
            children: [
              AppSwitchListItem(
                title: l10n.mergeTrashOriginals,
                leadingIcon: Icons.delete_outline,
                value: _trash,
                onChanged: (on) => setState(() => _trash = on),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
