import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/connection_controller.dart';
import '../../../core/search_history/search_history_controller.dart';
import '../data/document.dart';
import '../data/document_metadata.dart';
import '../data/document_query.dart';
import '../data/documents_repository.dart';

/// Holds the [DocumentQuery] the list shows. Sort, search, filters and
/// Library selection change it here; the list reloads on every change.
class DocumentQueryController extends Notifier<DocumentQuery> {
  @override
  DocumentQuery build() {
    // A new connection starts afresh: a Library or filter of the previous
    // Instance may not exist on the next one.
    ref.watch(instanceClientProvider);
    return const DocumentQuery();
  }

  /// Replaces the query with what [change] makes of it.
  void update(DocumentQuery Function(DocumentQuery query) change) =>
      state = change(state);

  void setSort(DocumentSort sort) => update((q) => q.copyWith(sort: sort));
}

final documentQueryProvider =
    NotifierProvider<DocumentQueryController, DocumentQuery>(
      DocumentQueryController.new,
    );

/// Searches the Document list for [text] by keywords, from wherever the
/// words were typed, keeping the filters and Library. The Documents search
/// field shows the words, and they become the newest keyword Recent Search.
void searchDocumentsFor(WidgetRef ref, String text) {
  ref
      .read(documentQueryProvider.notifier)
      .update((q) => q.copyWith(text: text.trim()));
  unawaited(
    ref.read(searchHistoryProvider(SearchKind.keyword).notifier).record(text),
  );
}

/// Shows the Documents with tag [tagId] in the Document list, such as from
/// a tag on the Document details, replacing search and filters with that one
/// tag, in Library [libraryId] (tag ids are namespaced per Library; null for
/// an Instance without Libraries). The sort order stays.
void showDocumentsWithTag(WidgetRef ref, int tagId, {int? libraryId}) {
  ref
      .read(documentQueryProvider.notifier)
      .update(
        (q) => DocumentQuery(
          sort: q.sort,
          tags: TagFilter([tagId]),
          libraryId: libraryId,
        ),
      );
}

/// Shows every readable Document in the Document list, clearing search,
/// filters and Library while keeping the sort order.
void showAllDocuments(WidgetRef ref) {
  ref
      .read(documentQueryProvider.notifier)
      .update((q) => DocumentQuery(sort: q.sort));
}

/// Shows Documents added on or after [from] in the Document list, replacing
/// search, filters and Library while keeping the sort order.
void showDocumentsAddedSince(WidgetRef ref, DateTime from) {
  ref
      .read(documentQueryProvider.notifier)
      .update(
        (q) => DocumentQuery(
          sort: q.sort,
          added: DayRange(from: from),
        ),
      );
}

/// How many Documents one page holds.
final documentPageSizeProvider = Provider<int>(
  (ref) => DocumentsRepository.pageSize,
);

/// The loaded part of the Document list.
class DocumentListState {
  const DocumentListState({
    required this.items,
    this.nextCursor,
    this.isLoadingMore = false,
    this.loadMoreError,
    this.refreshError,
  });

  final List<DocumentRow> items;

  /// Cursor of the next page; null once the last page is loaded.
  final String? nextCursor;

  final bool isLoadingMore;

  /// Why loading the next page failed; the loaded rows stay.
  final Object? loadMoreError;

  /// Why the last pull to refresh failed; the loaded rows stay. Set only
  /// by that failure, so the list can tell the user once.
  final Object? refreshError;

  bool get hasMore => nextCursor != null;

  DocumentListState copyWith({
    List<DocumentRow>? items,
    String? nextCursor,
    bool clearCursor = false,
    bool? isLoadingMore,
    Object? loadMoreError,
    bool clearError = false,
    Object? refreshError,
  }) => DocumentListState(
    items: items ?? this.items,
    nextCursor: clearCursor ? null : nextCursor ?? this.nextCursor,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    loadMoreError: clearError ? null : loadMoreError ?? this.loadMoreError,
    refreshError: refreshError,
  );
}

/// The Document list for the current [documentQueryProvider]: the first
/// page on build, more with [loadMore], a fresh start with [refresh].
///
/// Rows are deduplicated by id, because Companion Mode pages by page
/// number and a Document added meanwhile shifts the later pages.
class DocumentListController extends AsyncNotifier<DocumentListState> {
  DocumentsRepository? _repository;
  DocumentQuery _query = const DocumentQuery();

  @override
  Future<DocumentListState> build() async {
    _repository = ref.watch(documentsRepositoryProvider);
    _query = ref.watch(documentQueryProvider);
    return _firstPage();
  }

  Future<DocumentListState> _firstPage() async {
    final repository = _repository;
    if (repository == null) return const DocumentListState(items: []);
    final page = await repository.fetchPage(
      _query,
      limit: ref.read(documentPageSizeProvider),
    );
    return DocumentListState(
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
    final query = _query;
    state = AsyncData(current.copyWith(isLoadingMore: true, clearError: true));
    try {
      final page = await repository.fetchPage(
        query,
        cursor: current.nextCursor,
        limit: ref.read(documentPageSizeProvider),
      );
      // The query changed meanwhile: this page belongs to the old list.
      if (!ref.mounted || query != _query) return;
      state = AsyncData(
        DocumentListState(
          items: _unique([...current.items, ...page.items]),
          nextCursor: page.nextCursor,
        ),
      );
    } catch (error) {
      if (!ref.mounted || query != _query) return;
      state = AsyncData(
        current.copyWith(isLoadingMore: false, loadMoreError: error),
      );
    }
  }

  /// Loads the first page again, keeping the rows on screen meanwhile.
  /// When that fails the rows stay and [DocumentListState.refreshError]
  /// says why; without rows the failure is the list's error.
  Future<void> refresh() async {
    final query = _query;
    final result = await AsyncValue.guard(_firstPage);
    if (!ref.mounted || query != _query) return;
    final current = state.hasError ? null : state.value;
    state = result.hasError && current != null
        ? AsyncData(current.copyWith(refreshError: result.error))
        : result;
  }

  /// Removes Document [id] from the loaded list immediately after it was
  /// deleted on the Instance.
  void removeDocument(int id) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(
      current.copyWith(
        items: [
          for (final item in current.items)
            if (item.id != id) item,
        ],
      ),
    );
  }

  static List<DocumentRow> _unique(List<DocumentRow> rows) {
    final seen = <int>{};
    return [
      for (final row in rows)
        if (seen.add(row.id)) row,
    ];
  }
}

final documentListProvider =
    AsyncNotifierProvider<DocumentListController, DocumentListState>(
      DocumentListController.new,
      // Failures are shown with a "try again" action instead.
      retry: (_, _) => null,
    );

/// Names for the ids in the rows. Empty while disconnected.
final documentMetadataProvider = FutureProvider<DocumentMetadata>((ref) async {
  final repository = ref.watch(documentsRepositoryProvider);
  if (repository == null) return DocumentMetadata.empty;
  return repository.fetchMetadata();
}, retry: (_, _) => null);

/// The thumbnail bytes of one Document (cached on disk by the repository).
final documentThumbnailProvider = FutureProvider.autoDispose
    .family<Uint8List?, int>((ref, id) async {
      final repository = ref.watch(documentsRepositoryProvider);
      if (repository == null) return null;
      return repository.thumbnail(id);
    }, retry: (_, _) => null);
