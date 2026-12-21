import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../calendar/presentation/calendar_providers.dart';
import '../../home/presentation/overview_stats.dart';
import '../../home/presentation/recent_documents.dart';
import 'document_detail_controller.dart';
import 'document_filters.dart';
import 'document_list_controller.dart';
import 'document_selection.dart';
import 'semantic_search_controller.dart';

/// The one place that knows which local views show Documents. Callers say
/// what happened to Documents on the Instance; this refreshes every view
/// that shows them, so no view is forgotten.
class DocumentInvalidation {
  DocumentInvalidation(this._ref);

  final Ref _ref;

  /// The metadata of the Documents [ids] changed (an edit or a bulk edit):
  /// their detail, the names (an edit may create one), the Document list
  /// and every view aggregating Documents.
  void documentsChanged(Iterable<int> ids) {
    for (final id in ids) {
      _ref.invalidate(documentDetailProvider(id));
    }
    _ref.invalidate(documentMetadataProvider);
    _refreshList();
    _refreshAggregateViews();
  }

  /// The file of Document [id] changed (its pages were edited, or an edit
  /// undone): its detail (page count), file and thumbnail, the Document
  /// list and every view aggregating Documents.
  void documentFileChanged(int id) {
    _invalidateDocument(id);
    _refreshList();
    _refreshAggregateViews();
  }

  /// Refreshes the Document list in place, keeping it on screen.
  void _refreshList() {
    // Reading a list nobody shows would only start loading it.
    if (_ref.read(documentListProvider.exists)) {
      _ref.read(documentListProvider.notifier).refresh();
    }
  }

  /// A Document was added (an upload stored), or its processing ended and
  /// gave it a title, tags and other metadata: the names (processing may
  /// create one), the Document list and every view aggregating Documents.
  void documentsAdded() {
    _ref.invalidate(documentMetadataProvider);
    _refreshList();
    _refreshAggregateViews();
  }

  /// The Documents [ids] were deleted: see [removalBatch], all at once.
  void documentsRemoved(Iterable<int> ids) {
    final batch = removalBatch();
    ids.forEach(batch.removed);
    batch.finish();
  }

  /// A batch of Documents deleted one after the other. Each one leaves the
  /// Document list and the selection as it goes, and its detail, file and
  /// thumbnail are dropped; the views aggregating Documents are refreshed
  /// once, when the batch finishes.
  DocumentRemovalBatch removalBatch() => DocumentRemovalBatch._(this);

  /// The trashed Documents [ids] were purged: their detail, file and
  /// thumbnail are dropped. No other view shows trashed Documents.
  void documentsPurged(Iterable<int> ids) => ids.forEach(_invalidateDocument);

  /// The Documents [ids] came back from the Trash: the Document list loads
  /// again and every view aggregating Documents is refreshed.
  void documentsRestored(Iterable<int> ids) {
    ids.forEach(_invalidateDocument);
    _ref.invalidate(documentListProvider);
    _refreshAggregateViews();
  }

  /// A tag, correspondent or document type was created: the names. No
  /// Document carries it yet.
  void metadataCreated() => _ref.invalidate(documentMetadataProvider);

  /// A tag, correspondent or document type was renamed or deleted: the
  /// names, and the Document list and its filter counts, which show it.
  void metadataChanged() {
    _ref.invalidate(documentMetadataProvider);
    _ref.invalidate(documentListProvider);
    _ref.invalidate(documentFacetsProvider);
  }

  void _removeLocally(int id) {
    // Reading a list or selection nobody shows would only create it.
    if (_ref.read(documentListProvider.exists)) {
      _ref.read(documentListProvider.notifier).removeDocument(id);
    }
    if (_ref.read(documentSelectionProvider.exists) &&
        _ref.read(documentSelectionProvider) == id) {
      _ref.read(documentSelectionProvider.notifier).close();
    }
    _invalidateDocument(id);
  }

  void _invalidateDocument(int id) {
    _ref.invalidate(documentDetailProvider(id));
    _ref.invalidate(documentFileProvider(id));
    _ref.invalidate(documentThumbnailProvider(id));
  }

  /// Views that count, search or list Documents beside the Document list.
  void _refreshAggregateViews() {
    _ref.invalidate(documentFacetsProvider);
    _ref.invalidate(recentDocumentsPageProvider);
    _ref.invalidate(overviewRecentAddedCountProvider);
    _ref.invalidate(semanticResultsProvider);
    // Calendar dates carry the Document's title and follow its date.
    _ref.invalidate(calendarEventsProvider);
    _ref.invalidate(allUpcomingEventsProvider);
  }
}

/// See [DocumentInvalidation.removalBatch].
class DocumentRemovalBatch {
  DocumentRemovalBatch._(this._invalidation);

  final DocumentInvalidation _invalidation;
  bool _removedAny = false;

  /// Document [id] was deleted.
  void removed(int id) {
    _invalidation._removeLocally(id);
    _removedAny = true;
  }

  /// The batch is over: refreshes the views aggregating Documents if any
  /// was deleted.
  void finish() {
    if (_removedAny) _invalidation._refreshAggregateViews();
    _removedAny = false;
  }
}

final documentInvalidationProvider = Provider<DocumentInvalidation>(
  DocumentInvalidation.new,
);
