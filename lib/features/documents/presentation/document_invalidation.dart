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
    // Reading a list nobody shows would only start loading it.
    if (_ref.read(documentListProvider.exists)) {
      _ref.read(documentListProvider.notifier).refresh();
    }
    _refreshAggregateViews();
  }

  /// The Documents [ids] are gone (deleted, or purged from the Trash): they
  /// leave the Document list and the selection, and their detail, file and
  /// thumbnail are dropped.
  ///
  /// Pass [refreshViews] false where the aggregate views do not show them
  /// (a purge from the Trash), or while a batch goes on; refresh them once
  /// at its end by passing the whole batch.
  void documentsRemoved(Iterable<int> ids, {bool refreshViews = true}) {
    final list = _ref.read(documentListProvider.exists)
        ? _ref.read(documentListProvider.notifier)
        : null;
    final selection = _ref.read(documentSelectionProvider.exists)
        ? _ref.read(documentSelectionProvider)
        : null;
    for (final id in ids) {
      list?.removeDocument(id);
      _invalidateDocument(id);
      if (selection == id) {
        _ref.read(documentSelectionProvider.notifier).close();
      }
    }
    if (refreshViews) _refreshAggregateViews();
  }

  /// The Documents [ids] came back from the Trash: the Document list loads
  /// again and every view aggregating Documents is refreshed.
  void documentsRestored(Iterable<int> ids) {
    ids.forEach(_invalidateDocument);
    _ref.invalidate(documentListProvider);
    _refreshAggregateViews();
  }

  /// Tags, correspondents or document types changed: their names. When
  /// [documentsAffected] (a rename or a delete), the Document list and its
  /// filter counts load again too.
  void metadataChanged({required bool documentsAffected}) {
    _ref.invalidate(documentMetadataProvider);
    if (documentsAffected) {
      _ref.invalidate(documentListProvider);
      _ref.invalidate(documentFacetsProvider);
    }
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

final documentInvalidationProvider = Provider<DocumentInvalidation>(
  DocumentInvalidation.new,
);
