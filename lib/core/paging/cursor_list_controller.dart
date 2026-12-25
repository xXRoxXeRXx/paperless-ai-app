import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../instance/cursor_page.dart';

/// The loaded part of a cursor-paged list.
class CursorListState<T> {
  const CursorListState({
    required this.items,
    this.nextCursor,
    this.isLoadingMore = false,
    this.loadMoreError,
    this.refreshError,
  });

  final List<T> items;

  /// Cursor of the next page; null once the last page is loaded.
  final String? nextCursor;

  final bool isLoadingMore;

  /// Why loading the next page failed; the loaded items stay.
  final Object? loadMoreError;

  /// Why the last pull to refresh failed; the loaded items stay. Set only
  /// by that failure, so the list can tell the user once.
  final Object? refreshError;

  bool get hasMore => nextCursor != null;

  CursorListState<T> copyWith({
    List<T>? items,
    bool? isLoadingMore,
    Object? loadMoreError,
    bool clearError = false,
    Object? refreshError,
  }) => CursorListState(
    items: items ?? this.items,
    nextCursor: nextCursor,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    loadMoreError: clearError ? null : loadMoreError ?? this.loadMoreError,
    refreshError: refreshError,
  );
}

/// A cursor-paged list: the first page from [loadFirstPage] (call it from
/// `build`), more with [loadMore], a fresh start with [refresh].
///
/// Items are deduplicated by [idOf], because a list paged by page number
/// shifts its later pages when an item is added meanwhile.
abstract class CursorListController<T>
    extends AsyncNotifier<CursorListState<T>> {
  /// Counts the refreshes started and landed; a page loaded across one
  /// belongs to the list before it.
  int _generation = 0;

  /// Fetches the page at [cursor]; the first page for null.
  @protected
  Future<CursorPage<T>> fetchPage(String? cursor);

  /// What makes [item] the same item on another page.
  @protected
  Object idOf(T item);

  /// Fetches the first page as the whole list.
  @protected
  Future<CursorListState<T>> loadFirstPage() async {
    final page = await fetchPage(null);
    return CursorListState(
      items: _unique(page.items),
      nextCursor: page.nextCursor,
    );
  }

  /// Loads the next page, unless every page is loaded or one is loading.
  Future<void> loadMore() async {
    final current = state.value;
    if (current == null ||
        !current.hasMore ||
        current.isLoadingMore ||
        state.isLoading) {
      return;
    }
    // The page belongs to this list only while it is not rebuilt (its
    // source changed) and no refresh starts or lands.
    final ref = this.ref;
    final generation = _generation;
    state = AsyncData(current.copyWith(isLoadingMore: true, clearError: true));
    try {
      final page = await fetchPage(current.nextCursor);
      if (!ref.mounted || generation != _generation) return;
      final latest = state.value ?? current;
      state = AsyncData(
        CursorListState(
          items: _unique([...latest.items, ...page.items]),
          nextCursor: page.nextCursor,
        ),
      );
    } catch (error) {
      if (!ref.mounted || generation != _generation) return;
      final latest = state.value ?? current;
      state = AsyncData(
        latest.copyWith(isLoadingMore: false, loadMoreError: error),
      );
    }
  }

  /// Loads the first page again, keeping the items on screen meanwhile.
  /// When that fails the items stay and [CursorListState.refreshError]
  /// says why; without items the failure is the list's error.
  Future<void> refresh() async {
    final ref = this.ref;
    _generation++;
    final result = await AsyncValue.guard(loadFirstPage);
    // Rebuilt meanwhile: the first page belongs to the old list.
    if (!ref.mounted) return;
    _generation++;
    final current = state.hasError ? null : state.value;
    state = result.hasError && current != null
        // A page loading meanwhile was dropped, so none is loading now.
        ? AsyncData(
            current.copyWith(isLoadingMore: false, refreshError: result.error),
          )
        : result;
  }

  /// Removes the loaded items that match [test] in place, such as one
  /// deleted on the Instance. A page loading meanwhile does not bring
  /// them back.
  ///
  /// While the list loads again because its source changed, the items still
  /// shown may be those of another Account: it then loads once more instead.
  void removeWhere(bool Function(T item) test) {
    if (state.isReloading) {
      ref.invalidateSelf();
      return;
    }
    final current = state.value;
    if (current == null) return;
    state = AsyncData(
      current.copyWith(
        items: [
          for (final item in current.items)
            if (!test(item)) item,
        ],
      ),
    );
  }

  List<T> _unique(Iterable<T> items) {
    final seen = <Object>{};
    return [
      for (final item in items)
        if (seen.add(idOf(item))) item,
    ];
  }
}
