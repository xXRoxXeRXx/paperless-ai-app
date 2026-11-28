import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../core/widgets/app_list_footer.dart';
import '../../../core/widgets/app_refresh.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/document.dart';
import '../data/document_query.dart';
import '../data/documents_repository.dart';
import 'document_card.dart';
import 'document_delete.dart';
import 'document_list_controller.dart';
import 'document_multiselect.dart';
import 'document_row.dart';
import 'document_view_mode.dart';

/// The scrolling Document list with its loading, empty and error states.
/// Loads the next page when its end comes into view; pull to refresh.
class DocumentListView extends ConsumerWidget {
  const DocumentListView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(documentListProvider);
    final list = ref.read(documentListProvider.notifier);
    final loaded = state.value;
    final isMultiselect = ref.watch(documentMultiselectActiveProvider);
    final caps = ref.watch(capabilitiesProvider).value;

    // A failed pull to refresh keeps the rows; say so without hiding them.
    ref.listen(documentListProvider.select((s) => s.value?.refreshError), (
      _,
      error,
    ) {
      if (error == null) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.documentsRefreshFailed(errorText(l10n, error))),
        ),
      );
    });

    if (state.hasError && !state.isLoading) {
      return _scrollableState(
        list.refresh,
        AppStateView.error(
          title: l10n.documentsLoadFailed,
          message: errorText(l10n, state.error),
          actionLabel: l10n.tryAgain,
          onAction: () => ref.invalidate(documentListProvider),
        ),
      );
    }
    if (loaded == null || (state.isLoading && !state.isRefreshing)) {
      return const AppStateView.loading();
    }
    if (loaded.items.isEmpty) {
      final narrowed = ref.watch(
        documentQueryProvider.select(
          (q) => q.copyWith(sort: DocumentSort.newestCreated) != _unnarrowed,
        ),
      );
      return _scrollableState(
        list.refresh,
        narrowed
            ? AppStateView(
                icon: Icons.search_off,
                title: l10n.searchNoResultsTitle,
                message: l10n.searchNoResultsBody,
              )
            : AppStateView(
                icon: Icons.inbox_outlined,
                title: l10n.documentsEmptyTitle,
                message: l10n.documentsEmptyBody,
              ),
      );
    }

    final viewMode = ref.watch(documentViewModeProvider);
    if (viewMode == DocumentViewMode.grid) {
      return AppRefresh(
        onRefresh: list.refresh,
        enabled: !isMultiselect,
        child: _DocumentGrid(
          loaded: loaded,
          onLoadMore: list.loadMore,
          isMultiselect: isMultiselect,
          caps: caps,
        ),
      );
    }

    return AppRefresh(
      onRefresh: list.refresh,
      enabled: !isMultiselect,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        // The add-Document button floats over the list's end.
        padding: listPagePadding.copyWith(
          bottom: isMultiselect
              ? AppSpacingTokens.md
              : AppSizeTokens.fabClearance,
        ),
        itemCount: loaded.items.length + (loaded.hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index < loaded.items.length) {
            final row = loaded.items[index];
            final canDelete =
                caps?.canDeleteDocument(libraryId: row.libraryId) ?? false;
            return appListSegment(
              index: index,
              count: loaded.items.length,
              child: _DocumentListRowItem(
                key: ValueKey(row.id),
                row: row,
                canDelete: canDelete,
                isMultiselect: isMultiselect,
              ),
            );
          }
          return _LoadMoreFooter(loaded: loaded, onLoadMore: list.loadMore);
        },
      ),
    );
  }

  /// The query without search or filters; anything else narrows the list.
  static const _unnarrowed = DocumentQuery();

  /// A state that can still be pulled to refresh.
  static Widget _scrollableState(
    Future<void> Function() onRefresh,
    Widget child,
  ) => AppRefresh(
    onRefresh: onRefresh,
    child: CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [SliverFillRemaining(hasScrollBody: false, child: child)],
    ),
  );
}

class _DocumentListRowItem extends ConsumerWidget {
  const _DocumentListRowItem({
    super.key,
    required this.row,
    required this.canDelete,
    required this.isMultiselect,
  });

  final DocumentRow row;
  final bool canDelete;
  final bool isMultiselect;

  Future<bool> _confirmAndDeleteForSwipe(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showAppConfirmDialog(
      context,
      icon: Icons.delete_outline,
      title: l10n.detailDeleteConfirmTitle,
      body: l10n.detailDeleteConfirmBody(row.title),
      confirmLabel: l10n.detailDelete,
    );
    if (!confirmed || !context.mounted) return false;
    final repository = ref.read(documentsRepositoryProvider);
    if (repository == null) return false;
    try {
      await repository.deleteDocument(row.id);
      return true;
    } catch (error) {
      if (context.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(l10n.detailDeleteFailed(errorText(l10n, error))),
          ),
        );
      }
      return false;
    }
  }

  Future<void> _onDismissed(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    await finishDocumentDelete(ref, row.id);
    if (context.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.detailDeleted)));
    }
  }

  Future<void> _deleteViaAction(BuildContext context, WidgetRef ref) async {
    final deleted = await _confirmAndDeleteForSwipe(context, ref);
    if (deleted && context.mounted) {
      await _onDismissed(context, ref);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = isMultiselect
        ? ref.watch(documentIsMultiSelected(row.id))
        : false;
    final tile = DocumentRowTile(
      row: row,
      selectionMode: isMultiselect,
      isMultiSelected: selected,
      canSelect: canDelete,
      onTap: isMultiselect
          ? (canDelete
                ? () => ref
                      .read(documentMultiselectProvider.notifier)
                      .toggle(row.id)
                : null)
          : null,
      onLongPress: !isMultiselect && canDelete
          ? () => ref.read(documentMultiselectProvider.notifier).start(row.id)
          : null,
    );

    if (!canDelete || isMultiselect) return tile;

    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      customSemanticsActions: {
        CustomSemanticsAction(label: l10n.detailDelete): () =>
            _deleteViaAction(context, ref),
      },
      child: Dismissible(
        key: ValueKey('document-dismiss-${row.id}'),
        direction: DismissDirection.endToStart,
        confirmDismiss: (_) => _confirmAndDeleteForSwipe(context, ref),
        onDismissed: (_) => _onDismissed(context, ref),
        background: ColoredBox(
          color: colors.error,
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(
                end: AppSpacingTokens.lg,
              ),
              child: Icon(Icons.delete_outline, color: colors.onError),
            ),
          ),
        ),
        child: tile,
      ),
    );
  }
}

class _DocumentGrid extends StatelessWidget {
  const _DocumentGrid({
    required this.loaded,
    required this.onLoadMore,
    required this.isMultiselect,
    required this.caps,
  });

  final DocumentListState loaded;
  final VoidCallback onLoadMore;
  final bool isMultiselect;
  final Capabilities? caps;

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    // Two lines of titleSmall (~40dp) + one line of bodySmall (~16dp) +
    // breathing room, plus top/bottom content padding and the gap between.
    final textAreaHeight =
        2 * AppCardTokens.contentPadding +
        AppSpacingTokens.xs +
        textScaler.scale(60);
    final bottomClearance = isMultiselect
        ? AppSpacingTokens.md
        : AppSizeTokens.fabClearance;

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth =
            (constraints.maxWidth - listPagePadding.horizontal).clamp(
              0.0,
              double.infinity,
            );
        const gap = AppCardTokens.gridSpacing;
        final crossAxisCount =
            ((availableWidth + gap) /
                    (AppCardTokens.gridMaxCrossAxisExtent + gap))
                .ceil()
                .clamp(2, 6);
        final cardWidth =
            (availableWidth - gap * (crossAxisCount - 1)) / crossAxisCount;
        final mainAxisExtent =
            (cardWidth / AppCardTokens.mediaAspectRatio) + textAreaHeight;

        return CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: listPagePadding.copyWith(
                bottom: loaded.hasMore ? 0 : bottomClearance,
              ),
              sliver: SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: crossAxisCount,
                  mainAxisSpacing: gap,
                  crossAxisSpacing: gap,
                  mainAxisExtent: mainAxisExtent,
                ),
                itemCount: loaded.items.length,
                itemBuilder: (context, index) {
                  final row = loaded.items[index];
                  final canDelete =
                      caps?.canDeleteDocument(libraryId: row.libraryId) ??
                      false;
                  return _DocumentGridCardItem(
                    key: ValueKey(row.id),
                    row: row,
                    canDelete: canDelete,
                    isMultiselect: isMultiselect,
                  );
                },
              ),
            ),
            if (loaded.hasMore)
              SliverPadding(
                padding: EdgeInsets.only(bottom: bottomClearance),
                sliver: SliverToBoxAdapter(
                  child: _LoadMoreFooter(
                    loaded: loaded,
                    onLoadMore: onLoadMore,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _DocumentGridCardItem extends ConsumerWidget {
  const _DocumentGridCardItem({
    super.key,
    required this.row,
    required this.canDelete,
    required this.isMultiselect,
  });

  final DocumentRow row;
  final bool canDelete;
  final bool isMultiselect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = isMultiselect
        ? ref.watch(documentIsMultiSelected(row.id))
        : false;
    return DocumentCardTile(
      row: row,
      selectionMode: isMultiselect,
      isMultiSelected: selected,
      canSelect: canDelete,
      onTap: isMultiselect
          ? (canDelete
                ? () => ref
                      .read(documentMultiselectProvider.notifier)
                      .toggle(row.id)
                : null)
          : null,
      onLongPress: !isMultiselect && canDelete
          ? () => ref.read(documentMultiselectProvider.notifier).start(row.id)
          : null,
    );
  }
}

class _LoadMoreFooter extends StatelessWidget {
  const _LoadMoreFooter({required this.loaded, required this.onLoadMore});

  final DocumentListState loaded;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (loaded.loadMoreError != null) {
      return AppListFooter.error(
        message: l10n.documentsLoadMoreFailed,
        actionLabel: l10n.tryAgain,
        onAction: onLoadMore,
      );
    }
    // The end of the list came into view: load the next page.
    if (!loaded.isLoadingMore) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) onLoadMore();
      });
    }
    return const AppListFooter.loading();
  }
}
