import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_list_footer.dart';
import '../../../core/widgets/app_refresh.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/document_query.dart';
import 'document_card.dart';
import 'document_list_controller.dart';
import 'document_row.dart';
import 'document_view_mode.dart';
import '../../../core/widgets/app_segmented_list.dart';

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
        child: _DocumentGrid(loaded: loaded, onLoadMore: list.loadMore),
      );
    }

    return AppRefresh(
      onRefresh: list.refresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        // The add-Document button floats over the list's end.
        padding: listPagePadding.copyWith(bottom: AppSizeTokens.fabClearance),
        itemCount: loaded.items.length + (loaded.hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index < loaded.items.length) {
            return appListSegment(
              index: index,
              count: loaded.items.length,
              child: DocumentRowTile(row: loaded.items[index]),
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

class _DocumentGrid extends StatelessWidget {
  const _DocumentGrid({required this.loaded, required this.onLoadMore});

  final DocumentListState loaded;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    // Two lines of titleSmall (~40dp) + one line of bodySmall (~16dp) +
    // breathing room, plus top/bottom content padding and the gap between.
    final textAreaHeight =
        2 * AppCardTokens.contentPadding +
        AppSpacingTokens.xs +
        textScaler.scale(60);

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
                bottom: loaded.hasMore ? 0 : AppSizeTokens.fabClearance,
              ),
              sliver: SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: crossAxisCount,
                  mainAxisSpacing: gap,
                  crossAxisSpacing: gap,
                  mainAxisExtent: mainAxisExtent,
                ),
                itemCount: loaded.items.length,
                itemBuilder: (context, index) =>
                    DocumentCardTile(row: loaded.items[index]),
              ),
            ),
            if (loaded.hasMore)
              SliverPadding(
                padding: const EdgeInsets.only(
                  bottom: AppSizeTokens.fabClearance,
                ),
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
