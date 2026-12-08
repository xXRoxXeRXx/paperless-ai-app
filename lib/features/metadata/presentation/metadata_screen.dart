import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button_group.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../core/widgets/app_fab.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_menu_button.dart';
import '../../../core/widgets/app_menu_chip.dart';
import '../../../core/widgets/app_refresh.dart';
import '../../../core/widgets/app_search_field.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../core/widgets/app_tonal_icon.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/metadata_repository.dart';
import 'metadata_controller.dart';
import 'metadata_editor_sheet.dart';

enum _MetadataRowAction { edit, delete }

/// Manages Tags, Correspondents and Document Types on the connected Instance.
///
/// Write actions (create, edit, delete) are gated by [Capabilities] (the
/// `metadata` scope and Library write roles in the Built-in Archive).
class MetadataScreen extends ConsumerStatefulWidget {
  const MetadataScreen({super.key});

  @override
  ConsumerState<MetadataScreen> createState() => _MetadataScreenState();
}

class _MetadataScreenState extends ConsumerState<MetadataScreen> {
  MetadataKind _kind = MetadataKind.tags;
  int? _libraryId;
  final TextEditingController _searchController = TextEditingController();
  bool _actionBusy = false;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController
      ..removeListener(_onSearchChanged)
      ..dispose();
    super.dispose();
  }

  void _onSearchChanged() => setState(() {});

  void _selectKind(MetadataKind next) {
    if (_kind == next) return;
    _searchController.clear();
    setState(() => _kind = next);
  }

  Future<void> _refresh() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(metadataItemsProvider(_kind).notifier).refresh();
    } catch (error) {
      _showSnackBar(
        messenger,
        l10n.metadataRefreshFailed(errorText(l10n, error)),
      );
    }
  }

  Future<void> _openEditor(
    Capabilities caps, {
    MetadataItem? existing,
    int? defaultLibraryId,
  }) async {
    if (_actionBusy) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final kind = _kind;
    String? savedName;
    final saved = await showMetadataEditorSheet(
      context,
      kind: kind,
      existing: existing,
      defaultLibraryId: defaultLibraryId,
      writableLibraries: caps.uploadLibraries,
      onSave:
          ({required name, libraryId, colorHex, required clearColor}) async {
            final notifier = ref.read(metadataItemsProvider(kind).notifier);
            if (existing == null) {
              final created = await notifier.create(
                name: name,
                libraryId: libraryId,
                colorHex: colorHex,
              );
              savedName = created.name;
            } else {
              await notifier.updateItem(
                existing.id,
                name: name,
                colorHex: colorHex,
                clearColor: clearColor,
              );
              savedName = name;
            }
          },
    );
    if (saved && savedName != null) {
      _showSnackBar(
        messenger,
        existing == null
            ? l10n.metadataCreated(savedName!)
            : l10n.metadataUpdated(savedName!),
      );
    }
  }

  Future<void> _deleteItem(MetadataItem item) async {
    if (_actionBusy) return;
    final l10n = AppLocalizations.of(context);
    final count = item.documentCount ?? 0;
    final confirmed = await showAppConfirmDialog(
      context,
      icon: Icons.delete_outline,
      title: _deleteTitle(l10n, _kind),
      body: count > 0
          ? l10n.metadataDeleteConfirmUsedBody(item.name, count)
          : l10n.metadataDeleteConfirmBody(item.name),
      confirmLabel: l10n.metadataDeleteAction,
    );
    if (!confirmed || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _actionBusy = true);
    try {
      await ref.read(metadataItemsProvider(_kind).notifier).deleteItem(item.id);
      _showSnackBar(messenger, l10n.metadataDeleted(item.name));
    } catch (error) {
      _showSnackBar(
        messenger,
        l10n.metadataDeleteFailed(item.name, errorText(l10n, error)),
      );
    } finally {
      if (mounted) setState(() => _actionBusy = false);
    }
  }

  void _showSnackBar(ScaffoldMessengerState messenger, String message) {
    if (!messenger.mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final capsAsync = ref.watch(capabilitiesProvider);
    final caps = capsAsync.value;
    final canRead = caps?.canRead ?? false;
    final itemsAsync = canRead ? ref.watch(metadataItemsProvider(_kind)) : null;
    final activeLibraryId =
        caps != null &&
            caps.hasLibraries &&
            caps.libraries.any((l) => l.id == _libraryId)
        ? _libraryId
        : null;
    final canCreate =
        caps != null &&
        caps.canRead &&
        caps.canManageMetadataItem(libraryId: activeLibraryId);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.metadataTitle)),
      floatingActionButton: canCreate
          ? AppFab(
              icon: Icons.add,
              onPressed: _actionBusy
                  ? null
                  : () => _openEditor(caps, defaultLibraryId: activeLibraryId),
              tooltip: _addTooltip(l10n, _kind),
            )
          : null,
      body: _buildBody(
        context,
        capsAsync: capsAsync,
        itemsAsync: itemsAsync,
        activeLibraryId: activeLibraryId,
        hasFab: canCreate,
      ),
    );
  }

  Widget _buildBody(
    BuildContext context, {
    required AsyncValue<Capabilities?> capsAsync,
    required AsyncValue<List<MetadataItem>>? itemsAsync,
    required int? activeLibraryId,
    required bool hasFab,
  }) {
    final l10n = AppLocalizations.of(context);
    if (capsAsync.isLoading && !capsAsync.hasValue) {
      return const AppStateView.loading();
    }
    if (capsAsync.hasError && !capsAsync.hasValue) {
      return AppStateView.error(
        title: l10n.capabilitiesCheckFailed,
        message: errorText(l10n, capsAsync.error),
        actionLabel: l10n.capabilitiesCheckAgain,
        onAction: () => ref.read(capabilitiesProvider.notifier).recheck(),
      );
    }
    final caps = capsAsync.value;
    if (caps == null) return const AppStateView.loading();
    if (!caps.canRead) {
      return AppStateView(
        icon: Icons.label_outline,
        title: l10n.metadataTitle,
        message: l10n.metadataMissingPermission,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacingTokens.md,
            AppSpacingTokens.sm,
            AppSpacingTokens.md,
            AppSpacingTokens.xs,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacingTokens.sm,
            children: [
              AppButtonGroup<MetadataKind>(
                selected: _kind,
                onChanged: _selectKind,
                options: [
                  AppButtonGroupOption(
                    value: MetadataKind.tags,
                    label: l10n.metadataTabTags,
                  ),
                  AppButtonGroupOption(
                    value: MetadataKind.correspondents,
                    label: l10n.metadataTabCorrespondents,
                  ),
                  AppButtonGroupOption(
                    value: MetadataKind.documentTypes,
                    label: l10n.metadataTabDocumentTypes,
                  ),
                ],
              ),
              AppSearchField(
                controller: _searchController,
                hint: _searchHint(l10n, _kind),
                clearTooltip: l10n.searchClear,
              ),
              if (caps.hasLibraries && caps.libraries.isNotEmpty)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: AppMenuChip<int?>(
                    icon: Icons.folder_copy_outlined,
                    tooltip: l10n.libraryFilterTooltip,
                    selected: activeLibraryId,
                    onSelected: (id) => setState(() => _libraryId = id),
                    options: [
                      AppMenuOption(value: null, label: l10n.libraryFilterAll),
                      for (final library in caps.libraries)
                        AppMenuOption(value: library.id, label: library.name),
                    ],
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: _buildListArea(
            context,
            caps: caps,
            itemsAsync: itemsAsync!,
            activeLibraryId: activeLibraryId,
            hasFab: hasFab,
          ),
        ),
      ],
    );
  }

  Widget _buildListArea(
    BuildContext context, {
    required Capabilities caps,
    required AsyncValue<List<MetadataItem>> itemsAsync,
    required int? activeLibraryId,
    required bool hasFab,
  }) {
    final l10n = AppLocalizations.of(context);
    if (itemsAsync.isLoading && !itemsAsync.hasValue) {
      return const AppStateView.loading();
    }
    if (itemsAsync.hasError && !itemsAsync.hasValue) {
      return AppStateView.error(
        title: l10n.metadataLoadFailedTitle,
        message: errorText(l10n, itemsAsync.error),
        actionLabel: l10n.tryAgain,
        onAction: () => ref.invalidate(metadataItemsProvider(_kind)),
      );
    }

    final allItems = itemsAsync.value ?? const <MetadataItem>[];
    final scopedItems = activeLibraryId == null
        ? allItems
        : [
            for (final item in allItems)
              if (item.libraryId == null || item.libraryId == activeLibraryId)
                item,
          ];
    final query = _searchController.text.trim().toLowerCase();
    final filtered = query.isEmpty
        ? scopedItems
        : [
            for (final item in scopedItems)
              if (item.name.toLowerCase().contains(query)) item,
          ];

    if (scopedItems.isEmpty) {
      final canCreateHere = caps.canManageMetadataItem(
        libraryId: activeLibraryId,
      );
      return AppRefresh(
        onRefresh: _refresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: AppStateView(
                icon: _emptyIcon(_kind),
                title: _emptyTitle(l10n, _kind),
                message: canCreateHere
                    ? l10n.metadataEmptyBody
                    : l10n.metadataEmptyReadOnlyBody,
              ),
            ),
          ],
        ),
      );
    }

    if (filtered.isEmpty) {
      return AppStateView(
        icon: Icons.search_off,
        title: l10n.metadataNoMatches,
      );
    }

    final libraryNames = {for (final l in caps.libraries) l.id: l.name};
    final showLibraryInSubtitle =
        caps.hasLibraries &&
        activeLibraryId == null &&
        caps.libraries.length > 1;

    return AppRefresh(
      onRefresh: _refresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: listPagePadding.copyWith(
          top: AppSpacingTokens.xs,
          bottom: hasFab ? AppSizeTokens.fabClearance : AppSpacingTokens.lg,
        ),
        itemCount: filtered.length,
        itemBuilder: (context, index) {
          final item = filtered[index];
          final canEdit = caps.canManageMetadataItem(libraryId: item.libraryId);
          final libName = showLibraryInSubtitle && item.libraryId != null
              ? libraryNames[item.libraryId]
              : null;
          final countText = item.documentCount == null
              ? null
              : l10n.metadataDocumentCount(item.documentCount!);
          final subtitleParts = [?libName, ?countText];
          final subtitle = subtitleParts.isEmpty
              ? null
              : subtitleParts.join(' · ');
          return appListSegment(
            index: index,
            count: filtered.length,
            child: _MetadataListRow(
              kind: _kind,
              item: item,
              subtitle: subtitle,
              canEdit: canEdit,
              busy: _actionBusy,
              onEdit: canEdit ? () => _openEditor(caps, existing: item) : null,
              onDelete: canEdit ? () => _deleteItem(item) : null,
            ),
          );
        },
      ),
    );
  }

  static String _searchHint(AppLocalizations l10n, MetadataKind kind) =>
      switch (kind) {
        MetadataKind.tags => l10n.filterSearchTags,
        MetadataKind.correspondents => l10n.filterSearchCorrespondents,
        MetadataKind.documentTypes => l10n.filterSearchDocumentTypes,
      };

  static String _addTooltip(AppLocalizations l10n, MetadataKind kind) =>
      switch (kind) {
        MetadataKind.tags => l10n.metadataAddTag,
        MetadataKind.correspondents => l10n.metadataAddCorrespondent,
        MetadataKind.documentTypes => l10n.metadataAddDocumentType,
      };

  static String _deleteTitle(AppLocalizations l10n, MetadataKind kind) =>
      switch (kind) {
        MetadataKind.tags => l10n.metadataDeleteTagTitle,
        MetadataKind.correspondents => l10n.metadataDeleteCorrespondentTitle,
        MetadataKind.documentTypes => l10n.metadataDeleteDocumentTypeTitle,
      };

  static String _emptyTitle(AppLocalizations l10n, MetadataKind kind) =>
      switch (kind) {
        MetadataKind.tags => l10n.metadataEmptyTagsTitle,
        MetadataKind.correspondents => l10n.metadataEmptyCorrespondentsTitle,
        MetadataKind.documentTypes => l10n.metadataEmptyDocumentTypesTitle,
      };

  static IconData _emptyIcon(MetadataKind kind) => switch (kind) {
    MetadataKind.tags => Icons.label_outline,
    MetadataKind.correspondents => Icons.person_outline,
    MetadataKind.documentTypes => Icons.description_outlined,
  };
}

class _MetadataListRow extends StatelessWidget {
  const _MetadataListRow({
    required this.kind,
    required this.item,
    required this.subtitle,
    required this.canEdit,
    required this.busy,
    this.onEdit,
    this.onDelete,
  });

  final MetadataKind kind;
  final MetadataItem item;
  final String? subtitle;
  final bool canEdit;
  final bool busy;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;

    final AppListLeading leading;
    if (kind == MetadataKind.tags && item.color != null) {
      leading = AppListLeading.widget(
        SizedBox.square(
          dimension: AppListTokens.leadingAvatar,
          child: Center(
            child: Container(
              width: AppSizeTokens.icon,
              height: AppSizeTokens.icon,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: item.color,
                border: Border.all(
                  color: colors.outlineVariant,
                  width: AppSizeTokens.hairline,
                ),
              ),
            ),
          ),
        ),
      );
    } else {
      final tone = switch (kind) {
        MetadataKind.tags => AppIconTone.primary,
        MetadataKind.correspondents => AppIconTone.secondary,
        MetadataKind.documentTypes => AppIconTone.tertiary,
      };
      leading = AppListLeading.tonalIcon(
        _MetadataScreenState._emptyIcon(kind),
        tone: tone,
      );
    }

    return AppListItem(
      leading: leading,
      title: item.name,
      titleMaxLines: 1,
      subtitle: subtitle,
      subtitleMaxLines: 1,
      onTap: canEdit && !busy ? onEdit : null,
      trailing: canEdit
          ? AppListTrailing.widget(
              AppActionMenuButton<_MetadataRowAction>(
                tooltip: l10n.metadataItemActionsTooltip,
                enabled: !busy,
                options: [
                  AppMenuOption(
                    value: _MetadataRowAction.edit,
                    label: l10n.metadataEditAction,
                    icon: Icons.edit_outlined,
                  ),
                  AppMenuOption(
                    value: _MetadataRowAction.delete,
                    label: l10n.metadataDeleteAction,
                    icon: Icons.delete_outline,
                  ),
                ],
                onSelected: (action) {
                  switch (action) {
                    case _MetadataRowAction.edit:
                      onEdit?.call();
                    case _MetadataRowAction.delete:
                      onDelete?.call();
                  }
                },
              ),
            )
          : null,
    );
  }
}
