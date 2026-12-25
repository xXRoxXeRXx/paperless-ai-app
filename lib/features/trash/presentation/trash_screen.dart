import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/capabilities/capabilities_text.dart';
import '../../../core/connection/connection_value.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_menu_button.dart';
import '../../../core/widgets/app_refresh.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_selection_check_avatar.dart';
import '../../../core/widgets/app_snack_bar.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../documents/presentation/document_list_controller.dart';
import '../../documents/presentation/document_thumbnail.dart';
import '../data/trashed_document.dart';
import 'trash_controller.dart';
import 'trash_feedback.dart';

enum _TrashRowAction { restore, purge }

/// Lists soft-deleted Documents in the Instance's Trash with single and
/// multi-select restore, permanent delete, and empty-trash actions gated by
/// [Capabilities].
class TrashScreen extends ConsumerStatefulWidget {
  const TrashScreen({super.key});

  @override
  ConsumerState<TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends ConsumerState<TrashScreen> {
  bool _actionBusy = false;

  bool _canSelect(Capabilities caps, TrashedDocument item) =>
      caps.canRestoreDocument(libraryId: item.libraryId) ||
      caps.canPurgeDocument(libraryId: item.libraryId);

  void _tell(ScaffoldMessengerState messenger, String? message) {
    if (message != null) showAppSnackBar(messenger, message);
  }

  Future<void> _refresh() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(trashProvider.notifier).refresh();
    } catch (error) {
      showAppSnackBar(
        messenger,
        l10n.trashRefreshFailed(errorText(l10n, error)),
      );
    }
  }

  Future<void> _restoreOne(TrashedDocument item) async {
    if (_actionBusy) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _actionBusy = true);
    try {
      final outcome = await ref.read(trashProvider.notifier).restore([item.id]);
      _tell(messenger, trashRestoreMessage(l10n, outcome));
    } finally {
      if (mounted) setState(() => _actionBusy = false);
    }
  }

  Future<void> _purgeOne(TrashedDocument item) async {
    if (_actionBusy) return;
    final confirmed = await confirmTrashPurge(
      context,
      count: 1,
      title: item.title,
    );
    if (!confirmed || !mounted) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _actionBusy = true);
    try {
      final outcome = await ref.read(trashProvider.notifier).purge([item.id]);
      _tell(messenger, trashPurgeMessage(l10n, outcome));
    } finally {
      if (mounted) setState(() => _actionBusy = false);
    }
  }

  Future<void> _restoreSelected(List<int> ids) async {
    if (ids.isEmpty) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final outcome = await ref
        .read(trashMultiselectProvider.notifier)
        .restoreSelected(ids: ids);
    if (outcome != null) {
      _tell(messenger, trashRestoreMessage(l10n, outcome));
    }
  }

  Future<void> _purgeSelected(List<int> ids) async {
    if (ids.isEmpty) return;
    final confirmed = await confirmTrashPurge(context, count: ids.length);
    if (!confirmed || !mounted) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final outcome = await ref
        .read(trashMultiselectProvider.notifier)
        .purgeSelected(ids: ids);
    if (outcome != null) {
      _tell(messenger, trashPurgeMessage(l10n, outcome));
    }
  }

  /// Empties the Trash: [count] Documents, the listed [purgeableIds] and
  /// every one beyond the listed page.
  Future<void> _emptyTrash(List<int> purgeableIds, {required int count}) async {
    if (purgeableIds.isEmpty || _actionBusy) return;
    final confirmed = await confirmEmptyTrash(context, count: count);
    if (!confirmed || !mounted) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _actionBusy = true);
    try {
      final outcome = await ref
          .read(trashProvider.notifier)
          .emptyTrash(purgeableIds);
      _tell(messenger, trashPurgeMessage(l10n, outcome));
    } finally {
      if (mounted) setState(() => _actionBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final capsAsync = ref.watch(capabilitiesProvider);
    final caps = capsAsync.current;
    final trashAsync = caps != null && caps.trash.isAvailable
        ? ref.watch(trashProvider)
        : null;
    final trash = trashAsync?.value;
    final items = trash?.items ?? const <TrashedDocument>[];
    final multiselect = ref.watch(trashMultiselectProvider);
    final busy = _actionBusy || multiselect.isBusy;

    final selectableIds = caps == null
        ? const <int>[]
        : [
            for (final item in items)
              if (_canSelect(caps, item)) item.id,
          ];
    final purgeableAllIds = caps == null
        ? const <int>[]
        : [
            for (final item in items)
              if (caps.canPurgeDocument(libraryId: item.libraryId)) item.id,
          ];
    // Emptying also reaches the Documents beyond the listed page.
    final emptyCount =
        purgeableAllIds.length + (trash?.total ?? 0) - items.length;
    final selectedRestorableIds = caps == null
        ? const <int>[]
        : [
            for (final item in items)
              if (multiselect.isSelected(item.id) &&
                  caps.canRestoreDocument(libraryId: item.libraryId))
                item.id,
          ];
    final selectedPurgeableIds = caps == null
        ? const <int>[]
        : [
            for (final item in items)
              if (multiselect.isSelected(item.id) &&
                  caps.canPurgeDocument(libraryId: item.libraryId))
                item.id,
          ];
    final allSelected =
        selectableIds.isNotEmpty &&
        selectableIds.every(multiselect.selectedIds.contains);

    return PopScope(
      canPop: !multiselect.isActive,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && multiselect.isActive) {
          ref.read(trashMultiselectProvider.notifier).clear();
        }
      },
      child: Scaffold(
        appBar: multiselect.isActive
            ? AppBar(
                leading: AppIconButton(
                  icon: Icons.close,
                  tooltip: l10n.documentsSelectionClose,
                  onPressed: busy
                      ? null
                      : () =>
                            ref.read(trashMultiselectProvider.notifier).clear(),
                ),
                title: Text(l10n.documentsSelectedCount(multiselect.count)),
                actions: [
                  AppIconButton(
                    icon: allSelected ? Icons.deselect : Icons.select_all,
                    tooltip: allSelected
                        ? l10n.documentsDeselectAll
                        : l10n.documentsSelectAll,
                    onPressed: busy
                        ? null
                        : () {
                            final ctrl = ref.read(
                              trashMultiselectProvider.notifier,
                            );
                            if (allSelected) {
                              ctrl.clear();
                            } else {
                              ctrl.selectAll(selectableIds);
                            }
                          },
                  ),
                  if (selectedRestorableIds.isNotEmpty)
                    AppIconButton(
                      icon: Icons.restore_from_trash,
                      tooltip: l10n.trashRestoreSelected,
                      onPressed: busy
                          ? null
                          : () => _restoreSelected(selectedRestorableIds),
                    ),
                  if (selectedPurgeableIds.isNotEmpty)
                    AppIconButton(
                      icon: Icons.delete_forever_outlined,
                      tooltip: l10n.trashDeleteSelectedForever,
                      onPressed: busy
                          ? null
                          : () => _purgeSelected(selectedPurgeableIds),
                    ),
                ],
              )
            : AppBar(
                title: Text(l10n.trashTitle),
                actions: [
                  if (purgeableAllIds.isNotEmpty)
                    AppIconButton(
                      icon: Icons.delete_sweep_outlined,
                      tooltip: l10n.trashEmptyAction,
                      onPressed: busy
                          ? null
                          : () =>
                                _emptyTrash(purgeableAllIds, count: emptyCount),
                    ),
                ],
              ),
        body: _buildBody(
          context,
          capsAsync: capsAsync,
          trashAsync: trashAsync,
          multiselect: multiselect,
          busy: busy,
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context, {
    required AsyncValue<Capabilities?> capsAsync,
    required AsyncValue<TrashPage>? trashAsync,
    required TrashMultiselectState multiselect,
    required bool busy,
  }) {
    final l10n = AppLocalizations.of(context);
    if (capsAsync.detectionFailed) {
      return AppStateView.error(
        title: l10n.capabilitiesCheckFailed,
        message: errorText(l10n, capsAsync.error),
        actionLabel: l10n.capabilitiesCheckAgain,
        onAction: () => ref.read(capabilitiesProvider.notifier).recheck(),
      );
    }
    final caps = capsAsync.current;
    if (caps == null) return const AppStateView.loading();
    if (!caps.trash.isAvailable) {
      return AppStateView(
        icon: Icons.delete_outline,
        title: l10n.trashTitle,
        message: unavailableReasonText(
          l10n,
          caps.trash,
          missingPermission: l10n.trashMissingPermission,
          disabledOnInstance: l10n.trashUnavailable,
        ),
      );
    }

    final state = trashAsync!;
    if (state.isLoading && !state.hasValue) {
      return const AppStateView.loading();
    }
    if (state.hasError && !state.hasValue) {
      return AppStateView.error(
        title: l10n.trashLoadFailedTitle,
        message: errorText(l10n, state.error),
        actionLabel: l10n.tryAgain,
        onAction: () => ref.invalidate(trashProvider),
      );
    }
    final items = state.value?.items ?? const <TrashedDocument>[];
    if (items.isEmpty) {
      return AppRefresh(
        onRefresh: _refresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: AppStateView(
                icon: Icons.delete_outline,
                title: l10n.trashEmptyTitle,
                message: caps.trashListsOwnedOrUnownedOnly
                    ? l10n.trashEmptyBodyNgx
                    : l10n.trashEmptyBody,
              ),
            ),
          ],
        ),
      );
    }

    return AppRefresh(
      onRefresh: _refresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: listPagePadding.copyWith(
          top: AppSpacingTokens.sm,
          bottom: AppSpacingTokens.lg,
        ),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];
          final canRestore = caps.canRestoreDocument(libraryId: item.libraryId);
          final canPurge = caps.canPurgeDocument(libraryId: item.libraryId);
          final selectable = canRestore || canPurge;
          final isSelected = multiselect.isSelected(item.id);
          return appListSegment(
            index: index,
            count: items.length,
            selected: multiselect.isActive && isSelected,
            child: _TrashListRow(
              item: item,
              canRestore: canRestore,
              canPurge: canPurge,
              selectionMode: multiselect.isActive,
              selected: isSelected,
              busy: busy,
              onTap: multiselect.isActive && selectable
                  ? () => ref
                        .read(trashMultiselectProvider.notifier)
                        .toggle(item.id)
                  : null,
              onLongPress: !multiselect.isActive && selectable
                  ? () => ref
                        .read(trashMultiselectProvider.notifier)
                        .start(item.id)
                  : null,
              onRestore: canRestore ? () => _restoreOne(item) : null,
              onPurge: canPurge ? () => _purgeOne(item) : null,
            ),
          );
        },
      ),
    );
  }
}

class _TrashListRow extends ConsumerWidget {
  const _TrashListRow({
    required this.item,
    required this.canRestore,
    required this.canPurge,
    required this.selectionMode,
    required this.selected,
    required this.busy,
    this.onTap,
    this.onLongPress,
    this.onRestore,
    this.onPurge,
  });

  final TrashedDocument item;
  final bool canRestore;
  final bool canPurge;
  final bool selectionMode;
  final bool selected;
  final bool busy;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onRestore;
  final VoidCallback? onPurge;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final metadata = ref.watch(documentMetadataProvider).currentValue;
    final correspondent = item.correspondentId == null
        ? null
        : metadata?.correspondentName(
            item.correspondentId!,
            libraryId: item.libraryId,
          );
    final selectable = canRestore || canPurge;

    Widget leading;
    if (selectionMode && selected) {
      leading = const AppSelectionCheckAvatar();
    } else {
      leading = DocumentThumbnail.listImage(item.id);
      if (selectionMode && !selectable) {
        leading = Opacity(
          opacity: AppOpacityTokens.disabledContent,
          child: leading,
        );
      }
    }

    final options = <AppMenuOption<_TrashRowAction>>[
      if (canRestore)
        AppMenuOption(
          value: _TrashRowAction.restore,
          label: l10n.trashRestore,
          icon: Icons.restore_from_trash,
        ),
      if (canPurge)
        AppMenuOption(
          value: _TrashRowAction.purge,
          label: l10n.trashDeleteForever,
          icon: Icons.delete_forever_outlined,
        ),
    ];

    return AppListItem(
      leading: AppListLeading.widget(leading),
      overline: correspondent,
      overlinePending:
          item.correspondentId != null &&
          ref.watch(documentNamesPendingProvider),
      title: item.title,
      titleMaxLines: 1,
      subtitle: _subtitle(context, l10n),
      subtitleMaxLines: 2,
      isThreeLine: true,
      enabled: !selectionMode || selectable,
      selected: selectionMode && selected,
      onTap: onTap,
      onLongPress: onLongPress,
      trailing: !selectionMode && options.isNotEmpty
          ? AppListTrailing.widget(
              AppActionMenuButton<_TrashRowAction>(
                tooltip: l10n.trashItemActionsTooltip,
                enabled: !busy,
                options: options,
                onSelected: (action) {
                  switch (action) {
                    case _TrashRowAction.restore:
                      onRestore?.call();
                    case _TrashRowAction.purge:
                      onPurge?.call();
                  }
                },
              ),
            )
          : null,
    );
  }

  String? _subtitle(BuildContext context, AppLocalizations l10n) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    final format = DateFormat.yMMMd(locale);
    final parts = <String>[];
    if (item.deletedAt case final deletedAt?) {
      final date = format.format(deletedAt);
      parts.add(
        item.deletedBy != null
            ? l10n.trashDeletedByOn(date, item.deletedBy!)
            : l10n.trashDeletedOn(date),
      );
    }
    if (item.purgeAt case final purgeAt?) {
      parts.add(l10n.trashAutoPurgeOn(format.format(purgeAt)));
    }
    return parts.isEmpty ? null : parts.join(' · ');
  }
}
