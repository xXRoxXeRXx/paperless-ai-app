import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../chat/presentation/chat_history_controller.dart';
import '../data/documents_repository.dart';
import 'document_invalidation.dart';
import 'pinned_documents_controller.dart';

/// Outcome of deleting several Documents at once.
class BatchDeleteResult {
  const BatchDeleteResult({
    required this.deleted,
    required this.failed,
    this.lastError,
  });

  final List<int> deleted;
  final List<int> failed;
  final Object? lastError;

  int get total => deleted.length + failed.length;
  bool get allSucceeded => failed.isEmpty;
  bool get noneSucceeded => deleted.isEmpty;
}

/// Outcome of deleting one Document.
sealed class DocumentDeleteOutcome {
  const DocumentDeleteOutcome();
}

/// The Document is gone from the Instance and from every local view.
final class DocumentDeleted extends DocumentDeleteOutcome {
  const DocumentDeleted();
}

/// The Instance did not delete the Document; local state is untouched.
final class DocumentDeleteFailed extends DocumentDeleteOutcome {
  const DocumentDeleteFailed(this.error);

  final Object error;
}

/// Permanently deletes Documents on the Instance and cleans up every piece
/// of local state derived from them: every view showing them (through
/// [DocumentInvalidation]), their Document Chat and their pin.
class DocumentDeleter {
  DocumentDeleter(this._ref);

  final Ref _ref;

  /// Deletes Document [id]; a failure is returned, never thrown.
  Future<DocumentDeleteOutcome> delete(int id) async {
    final outcome = await _deleteOne(id);
    if (outcome is DocumentDeleted && _ref.mounted) {
      _invalidation.documentsRemoved([id]);
    }
    return outcome;
  }

  /// Deletes each Document in [ids] best-effort: every Document that
  /// succeeds is removed locally right away, failures do not stop the
  /// remaining deletions, and the aggregate views are invalidated once at
  /// the end.
  Future<BatchDeleteResult> deleteAll(List<int> ids) async {
    final deleted = <int>[];
    final failed = <int>[];
    Object? lastError;
    for (final id in ids) {
      switch (await _deleteOne(id)) {
        case DocumentDeleted():
          deleted.add(id);
        case DocumentDeleteFailed(:final error):
          failed.add(id);
          lastError = error;
      }
    }
    if (deleted.isNotEmpty && _ref.mounted) {
      _invalidation.documentsRemoved(deleted);
    }
    return BatchDeleteResult(
      deleted: deleted,
      failed: failed,
      lastError: lastError,
    );
  }

  /// Deletes Document [id] on the Instance and removes it locally, except
  /// from the aggregate views.
  Future<DocumentDeleteOutcome> _deleteOne(int id) async {
    final repository = _ref.read(documentsRepositoryProvider);
    if (repository == null) {
      return DocumentDeleteFailed(StateError('Not connected'));
    }
    try {
      await repository.deleteDocument(id);
    } catch (error) {
      return DocumentDeleteFailed(error);
    }
    if (_ref.mounted) {
      _invalidation.documentsRemoved([id], refreshViews: false);
      try {
        await _ref
            .read(chatHistoryProvider.notifier)
            .delete(DocumentChatKey(id));
      } catch (_) {
        // The Document is gone either way; a Document Chat left on the
        // device is harmless and must not report the delete as failed.
      }
      try {
        await _ref.read(pinnedDocumentsProvider.notifier).unpin(id);
      } catch (_) {
        // Best-effort cleanup; must not report the delete as failed.
      }
    }
    return const DocumentDeleted();
  }

  DocumentInvalidation get _invalidation =>
      _ref.read(documentInvalidationProvider);
}

final documentDeleterProvider = Provider<DocumentDeleter>(DocumentDeleter.new);
