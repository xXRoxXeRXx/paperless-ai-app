import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/account_work.dart';
import '../../calendar/presentation/calendar_providers.dart';
import '../../chat/presentation/chat_history_controller.dart';
import '../../file_locations/data/file_locations.dart';
import '../../home/presentation/overview_stats.dart';
import '../../home/presentation/recent_documents.dart';
import 'document_detail_controller.dart';
import 'document_filters.dart';
import 'document_list_controller.dart';
import 'document_selection.dart';
import 'pinned_documents_controller.dart';
import 'semantic_search_controller.dart';

/// The one place that knows what the app keeps of Documents: the views that
/// show them, their Document Chats and their pins. Callers say what happened
/// to Documents on the Instance; this refreshes every view that shows them
/// and removes from the device what a trashed Document leaves behind.
///
/// What takes an [AccountWork] belongs to the Account of that work: the
/// views are refreshed only while it is active, the device is cleaned up
/// also when another one is. A clean-up that fails is not reported, as the
/// Document is gone either way.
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

  /// The Instance was asked to move the Documents [ids] to the Trash but
  /// has not confirmed it: they leave the views as in [documentsTrashed].
  /// Their Document Chats and pins stay, as it may still fail.
  void documentsLeaving(Iterable<int> ids, {required AccountWork work}) {
    if (!work.isActive) return;
    ids.forEach(_removeLocally);
    _refreshAggregateViews();
  }

  /// The Instance confirmed that the Documents [ids] are in the Trash: see
  /// [trashBatch], all at once.
  Future<void> documentsTrashed(
    Iterable<int> ids, {
    required AccountWork work,
  }) async {
    documentsLeaving(ids, work: work);
    await _forget(ids, work);
  }

  /// A batch of Documents trashed one after the other. Each one leaves the
  /// Document list and the selection as it goes, its detail, file and
  /// thumbnail are dropped, and its Document Chat and pin are removed from
  /// the device; the views aggregating Documents are refreshed once, when
  /// the batch finishes.
  DocumentTrashBatch trashBatch({required AccountWork work}) =>
      DocumentTrashBatch._(this, work);

  /// The trashed Documents [ids] were purged: their detail, file and
  /// thumbnail are dropped; no other view shows trashed Documents. A
  /// Document Chat or pin still left, as of a Document trashed outside the
  /// app, is removed from the device.
  Future<void> documentsPurged(
    Iterable<int> ids, {
    required AccountWork work,
  }) async {
    if (work.isActive) ids.forEach(_invalidateDocument);
    await _forget(ids, work);
  }

  /// The Documents [ids] came back from the Trash: the Document list loads
  /// again and every view aggregating Documents is refreshed. Document
  /// Chats and pins removed with the trashing do not come back.
  void documentsRestored(Iterable<int> ids, {required AccountWork work}) {
    if (!work.isActive) return;
    ids.forEach(_invalidateDocument);
    _ref.invalidate(documentListProvider);
    _refreshAggregateViews();
  }

  /// A tag, correspondent or document type was created: the names. No
  /// Document carries it yet.
  void metadataCreated() {
    _ref.invalidate(documentMetadataProvider);
    _ref.read(fileLocationsChangedProvider)();
  }

  /// A tag, correspondent or document type was renamed or deleted: the
  /// names, and the Document list and its filter counts, which show it.
  void metadataChanged() {
    _ref.invalidate(documentMetadataProvider);
    _ref.invalidate(documentListProvider);
    _ref.invalidate(documentFacetsProvider);
    _ref.read(fileLocationsChangedProvider)();
  }

  /// Removes the Document Chats and the pins, with their offline files, of
  /// the Documents [ids] from the device, in the Account of [work].
  Future<void> _forget(Iterable<int> ids, AccountWork work) async {
    for (final id in ids) {
      try {
        await _ref
            .read(chatHistoryProvider.notifier)
            .delete(DocumentChatKey(id), work: work);
      } catch (_) {
        // The Document is gone either way.
      }
      try {
        await _ref.read(pinnedDocumentsProvider.notifier).unpin(id, work: work);
      } catch (_) {
        // Best-effort, too.
      }
    }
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
    // So do the folders of the iOS Files app.
    _ref.read(fileLocationsChangedProvider)();
  }
}

/// See [DocumentInvalidation.trashBatch].
class DocumentTrashBatch {
  DocumentTrashBatch._(this._invalidation, this._work);

  final DocumentInvalidation _invalidation;
  final AccountWork _work;
  bool _trashedAny = false;

  /// The Instance confirmed that Document [id] is in the Trash. Completes
  /// once the device is cleaned up; the views are refreshed at once.
  Future<void> trashed(int id) async {
    if (_work.isActive) _invalidation._removeLocally(id);
    _trashedAny = true;
    await _invalidation._forget([id], _work);
  }

  /// The batch is over: refreshes the views aggregating Documents if any
  /// was trashed.
  void finish() {
    if (_trashedAny && _work.isActive) _invalidation._refreshAggregateViews();
    _trashedAny = false;
  }
}

final documentInvalidationProvider = Provider<DocumentInvalidation>(
  DocumentInvalidation.new,
);
