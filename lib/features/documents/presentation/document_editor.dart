import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/account_work.dart';
import '../data/document_update.dart';
import '../data/documents_repository.dart';
import 'document_invalidation.dart';

/// Changes the metadata of Documents on the Instance, then refreshes every
/// local view showing them through [DocumentInvalidation]. Failures are
/// thrown. Once the user left the Account ([AccountWork]), no view is
/// refreshed and a failure is an [AccountChanged].
class DocumentEditor {
  DocumentEditor(this._ref);

  final Ref _ref;

  DocumentsRepository _repositoryOf(AccountWork work) {
    final repository = work.read(documentsRepositoryProvider);
    if (repository == null) throw StateError('Not connected');
    return repository;
  }

  DocumentInvalidation get _invalidation =>
      _ref.read(documentInvalidationProvider);

  /// Applies [update] to Document [id] and returns it as saved, with what
  /// the Instance noted.
  Future<DocumentUpdateResult> update(int id, DocumentUpdate update) async {
    final work = AccountWork.start(_ref);
    final repository = _repositoryOf(work);
    final saved = await work.send(() => repository.updateDocument(id, update));
    if (_ref.mounted && work.isActive) _invalidation.documentsChanged([id]);
    return saved;
  }

  /// Applies [edit] to every Document in [ids] best-effort.
  Future<DocumentBulkEditResult> bulkEdit(
    List<int> ids,
    DocumentBulkEdit edit,
  ) async {
    final work = AccountWork.start(_ref);
    final repository = _repositoryOf(work);
    final result = await work.send(() => repository.bulkEdit(ids, edit));
    if (result.succeeded.isNotEmpty && _ref.mounted && work.isActive) {
      _invalidation.documentsChanged(result.succeeded);
    }
    return result;
  }
}

final documentEditorProvider = Provider<DocumentEditor>(DocumentEditor.new);
