import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../calendar/presentation/calendar_providers.dart';
import '../../home/presentation/recent_documents.dart';
import '../data/document_detail.dart';
import '../data/document_update.dart';
import '../data/documents_repository.dart';
import 'document_detail_controller.dart';
import 'document_filters.dart';
import 'document_list_controller.dart';
import 'semantic_search_controller.dart';

/// Changes the metadata of Documents on the Instance, then refreshes every
/// local view showing it: the opened Document, the Document list with its
/// filter counts, the names of tags, correspondents and document types,
/// the Calendar, and the views that aggregate Documents. Failures are
/// thrown.
class DocumentEditor {
  DocumentEditor(this._ref);

  final Ref _ref;

  DocumentsRepository get _repository {
    final repository = _ref.read(documentsRepositoryProvider);
    if (repository == null) throw StateError('Not connected');
    return repository;
  }

  /// Applies [update] to Document [id] and returns it as saved.
  Future<DocumentDetail> update(int id, DocumentUpdate update) async {
    final saved = await _repository.updateDocument(id, update);
    if (_ref.mounted) {
      _ref.invalidate(documentDetailProvider(id));
      _refreshViews();
    }
    return saved;
  }

  /// Applies [edit] to every Document in [ids] best-effort.
  Future<DocumentBulkEditResult> bulkEdit(
    List<int> ids,
    DocumentBulkEdit edit,
  ) async {
    final result = await _repository.bulkEdit(ids, edit);
    if (result.succeeded.isNotEmpty && _ref.mounted) {
      for (final id in result.succeeded) {
        _ref.invalidate(documentDetailProvider(id));
      }
      _refreshViews();
    }
    return result;
  }

  void _refreshViews() {
    // A new name may have been created and counts changed.
    _ref.invalidate(documentMetadataProvider);
    _ref.invalidate(documentFacetsProvider);
    _ref.invalidate(recentDocumentsPageProvider);
    _ref.invalidate(semanticResultsProvider);
    // Calendar dates carry the Document's title and may follow its date.
    _ref.invalidate(calendarEventsProvider);
    _ref.invalidate(allUpcomingEventsProvider);
    _ref.read(documentListProvider.notifier).refresh();
  }
}

final documentEditorProvider = Provider<DocumentEditor>(DocumentEditor.new);
