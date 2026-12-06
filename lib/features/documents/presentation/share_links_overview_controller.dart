import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/documents_repository.dart';
import '../data/share_link.dart';
import 'share_links_controller.dart';

/// Which Share Links the app-wide overview shows.
enum ShareLinksFilter { active, expired }

/// How many Share Links one overview page holds.
final shareLinksPageSizeProvider = Provider<int>(
  (ref) => DocumentsRepository.pageSize,
);

/// The loaded part of the app-wide Share Links list for one [ShareLinksFilter].
class ShareLinksOverviewState {
  const ShareLinksOverviewState({
    required this.items,
    this.nextCursor,
    this.isLoadingMore = false,
    this.loadMoreError,
    this.refreshError,
  });

  final List<ShareLink> items;

  /// Cursor of the next page; null once the last page is loaded.
  final String? nextCursor;

  final bool isLoadingMore;

  /// Why loading the next page failed; the loaded rows stay.
  final Object? loadMoreError;

  /// Why the last pull to refresh failed; the loaded rows stay.
  final Object? refreshError;

  bool get hasMore => nextCursor != null;

  ShareLinksOverviewState copyWith({
    List<ShareLink>? items,
    bool? isLoadingMore,
    Object? loadMoreError,
    bool clearError = false,
    Object? refreshError,
  }) => ShareLinksOverviewState(
    items: items ?? this.items,
    nextCursor: nextCursor,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    loadMoreError: clearError ? null : loadMoreError ?? this.loadMoreError,
    refreshError: refreshError,
  );
}

/// Paged list of Share Links across all writable Libraries for [filter]
/// (`GET /api/share-links`), newest first.
class ShareLinksOverviewController
    extends AsyncNotifier<ShareLinksOverviewState> {
  ShareLinksOverviewController(this.filter);

  final ShareLinksFilter filter;
  DocumentsRepository? _repository;

  @override
  Future<ShareLinksOverviewState> build() async {
    _repository = ref.watch(documentsRepositoryProvider);
    return _firstPage();
  }

  Future<ShareLinksOverviewState> _firstPage() async {
    final repository = _repository;
    if (repository == null) return const ShareLinksOverviewState(items: []);
    final page = await repository.fetchAllShareLinks(
      expired: filter == ShareLinksFilter.expired,
      limit: ref.read(shareLinksPageSizeProvider),
    );
    return ShareLinksOverviewState(
      items: _unique(page.items),
      nextCursor: page.nextCursor,
    );
  }

  /// Loads the next page, unless every page is loaded or one is loading.
  Future<void> loadMore() async {
    final current = state.value;
    final repository = _repository;
    if (current == null ||
        repository == null ||
        !current.hasMore ||
        current.isLoadingMore ||
        state.isLoading) {
      return;
    }
    state = AsyncData(current.copyWith(isLoadingMore: true, clearError: true));
    try {
      final page = await repository.fetchAllShareLinks(
        expired: filter == ShareLinksFilter.expired,
        cursor: current.nextCursor,
        limit: ref.read(shareLinksPageSizeProvider),
      );
      if (!ref.mounted) return;
      state = AsyncData(
        ShareLinksOverviewState(
          items: _unique([...current.items, ...page.items]),
          nextCursor: page.nextCursor,
        ),
      );
    } catch (error) {
      if (!ref.mounted) return;
      state = AsyncData(
        current.copyWith(isLoadingMore: false, loadMoreError: error),
      );
    }
  }

  /// Reloads the first page, keeping the current rows on screen while
  /// refreshing. On failure the rows stay and [ShareLinksOverviewState.refreshError]
  /// reports why.
  Future<void> refresh() async {
    final result = await AsyncValue.guard(_firstPage);
    if (!ref.mounted) return;
    final current = state.hasError ? null : state.value;
    state = result.hasError && current != null
        ? AsyncData(current.copyWith(refreshError: result.error))
        : result;
  }

  /// Revokes [link], removes it from this list in place, and invalidates the
  /// per-Document [shareLinksProvider] so both views stay in sync.
  Future<void> revoke(ShareLink link) async {
    final repository = ref.read(documentsRepositoryProvider);
    if (repository == null) throw StateError('Not connected');
    await repository.revokeShareLink(link.id);
    if (!ref.mounted) return;
    final current = state.value;
    if (current != null) {
      state = AsyncData(
        current.copyWith(
          items: [
            for (final item in current.items)
              if (item.id != link.id) item,
          ],
        ),
      );
    }
    ref.invalidate(shareLinksProvider(link.documentId));
  }

  static List<ShareLink> _unique(List<ShareLink> links) {
    final seen = <int>{};
    return [
      for (final link in links)
        if (seen.add(link.id)) link,
    ];
  }
}

/// The app-wide Share Links overview for one [ShareLinksFilter].
final shareLinksOverviewProvider = AsyncNotifierProvider.autoDispose
    .family<
      ShareLinksOverviewController,
      ShareLinksOverviewState,
      ShareLinksFilter
    >(ShareLinksOverviewController.new, retry: (_, _) => null);
