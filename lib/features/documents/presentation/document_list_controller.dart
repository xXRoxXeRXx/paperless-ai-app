import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/connection_controller.dart';
import '../../../core/connection/connection_value.dart';
import '../../../core/instance/cursor_page.dart';
import '../../../core/paging/cursor_list_controller.dart';
import '../../../core/search_history/search_history_controller.dart';
import '../data/document.dart';
import '../data/document_metadata.dart';
import '../data/document_query.dart';
import '../data/documents_repository.dart';
import '../data/saved_view.dart';
import 'document_sort_preference.dart';
import 'saved_views_controller.dart';

/// Holds the [DocumentQuery] the list shows. Sort, search, filters and
/// Library selection change it here; the list reloads on every change.
/// A change leaves an open Saved View ([openSavedViewProvider]): the list
/// shows the query again.
class DocumentQueryController extends Notifier<DocumentQuery> {
  @override
  DocumentQuery build() {
    // A new connection starts afresh: a Library or filter of the previous
    // Instance may not exist on the next one. The sort order is the one
    // last picked on the device.
    ref.watch(connectedCredentialsProvider);
    // Patched in once the stored sort order is read, rather than rebuilt,
    // so a filter set meanwhile (such as from the Overview) stays.
    ref.listen(documentSortPreferenceProvider, (previous, next) {
      final sort = next.value;
      if ((previous?.isLoading ?? true) && sort != null) {
        state = state.copyWith(sort: sort);
      }
    });
    final stored = ref.read(documentSortPreferenceProvider).value;
    return DocumentQuery(sort: stored ?? DocumentSort.newestCreated);
  }

  /// Replaces the query with what [change] makes of it, leaving an open
  /// Saved View.
  void update(DocumentQuery Function(DocumentQuery query) change) {
    ref.read(openSavedViewProvider.notifier).close();
    state = change(state);
  }

  /// Sorts the list by [sort] and keeps it for the next app start.
  void setSort(DocumentSort sort) {
    update((q) => q.copyWith(sort: sort));
    unawaited(ref.read(documentSortPreferenceProvider.notifier).select(sort));
  }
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
typedef DocumentListState = CursorListState<DocumentRow>;

/// The Document list for the current [documentQueryProvider], or for the
/// open Saved View ([openSavedViewProvider]) instead: the first page on
/// build, more with [loadMore], a fresh start with [refresh]. A change of
/// either rebuilds it, dropping a page that was loading.
class DocumentListController extends CursorListController<DocumentRow> {
  DocumentsRepository? _repository;
  DocumentQuery _query = const DocumentQuery();
  SavedView? _view;

  @override
  Future<DocumentListState> build() {
    _repository = ref.watch(documentsRepositoryProvider);
    _query = ref.watch(documentQueryProvider);
    _view = ref.watch(openSavedViewProvider);
    // Load once, in the stored sort order: until it is read the list stays
    // loading, and the query's update to it rebuilds this.
    final sortLoading = ref.watch(
      documentSortPreferenceProvider.select((s) => s.isLoading),
    );
    if (sortLoading) return Completer<DocumentListState>().future;
    return loadFirstPage();
  }

  @override
  Future<CursorPage<DocumentRow>> fetchPage(String? cursor) async {
    final repository = _repository;
    if (repository == null) return const CursorPage(items: []);
    final limit = ref.read(documentPageSizeProvider);
    if (_view?.query case final query?) {
      return repository.fetchSavedViewPage(query, cursor: cursor, limit: limit);
    }
    return repository.fetchPage(_query, cursor: cursor, limit: limit);
  }

  @override
  Object idOf(DocumentRow item) => item.id;

  /// Removes Document [id] from the loaded list immediately after it was
  /// deleted on the Instance.
  void removeDocument(int id) => removeWhere((row) => row.id == id);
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

/// Whether the names for the ids in the rows are still on their way, with
/// none of the current connection to show meanwhile, such as on start or
/// just after an Account switch. Rows show a placeholder where their tags
/// and correspondent go meanwhile. Not while the names are refreshed or
/// after they failed to load: the rows show what is known then.
final documentNamesPendingProvider = Provider<bool>((ref) {
  final metadata = ref.watch(documentMetadataProvider);
  return metadata.isLoading && metadata.currentValue == null;
});

/// The thumbnail bytes of one Document (cached on disk by the repository).
final documentThumbnailProvider = FutureProvider.autoDispose
    .family<Uint8List?, int>((ref, id) async {
      final repository = ref.watch(documentsRepositoryProvider);
      if (repository == null) return null;
      return repository.thumbnail(id);
    }, retry: (_, _) => null);
