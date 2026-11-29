import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../calendar/presentation/calendar_providers.dart';
import '../../chat/presentation/chat_history_controller.dart';
import '../../home/presentation/recent_documents.dart';
import '../data/documents_repository.dart';
import 'document_detail_controller.dart';
import 'document_list_controller.dart';
import 'document_selection.dart';
import 'semantic_search_controller.dart';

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
/// of local state derived from them: the Document list, the opened
/// Document, its detail, file and thumbnail, its Document Chat and the
/// views that aggregate Documents (recent, semantic results, calendar).
class DocumentDeleter {
  DocumentDeleter(this._ref);

  final Ref _ref;

  /// Deletes Document [id]; a failure is returned, never thrown.
  Future<DocumentDeleteOutcome> delete(int id) async {
    final repository = _ref.read(documentsRepositoryProvider);
    if (repository == null) {
      return DocumentDeleteFailed(StateError('Not connected'));
    }
    try {
      await repository.deleteDocument(id);
    } catch (error) {
      return DocumentDeleteFailed(error);
    }
    if (!_ref.mounted) return const DocumentDeleted();
    _forget(id);
    _invalidateAggregateViews();
    await _ref.read(chatHistoryProvider.notifier).delete(DocumentChatKey(id));
    return const DocumentDeleted();
  }

  /// Deletes each Document in [ids] best-effort: every Document that
  /// succeeds is forgotten locally right away, failures do not stop the
  /// remaining deletions, and the aggregate views are invalidated once at
  /// the end.
  Future<BatchDeleteResult> deleteAll(List<int> ids) async {
    final repository = _ref.read(documentsRepositoryProvider);
    if (repository == null) {
      return BatchDeleteResult(
        deleted: const [],
        failed: List.of(ids),
        lastError: StateError('Not connected'),
      );
    }
    final deleted = <int>[];
    final failed = <int>[];
    Object? lastError;
    for (final id in ids) {
      try {
        await repository.deleteDocument(id);
      } catch (error) {
        failed.add(id);
        lastError = error;
        continue;
      }
      deleted.add(id);
      if (_ref.mounted) {
        _forget(id);
        await _ref
            .read(chatHistoryProvider.notifier)
            .delete(DocumentChatKey(id));
      }
    }
    if (deleted.isNotEmpty && _ref.mounted) _invalidateAggregateViews();
    return BatchDeleteResult(
      deleted: deleted,
      failed: failed,
      lastError: lastError,
    );
  }

  void _forget(int id) {
    _ref.read(documentListProvider.notifier).removeDocument(id);
    _ref.invalidate(documentDetailProvider(id));
    _ref.invalidate(documentFileProvider(id));
    _ref.invalidate(documentThumbnailProvider(id));
    if (_ref.read(documentSelectionProvider) == id) {
      _ref.read(documentSelectionProvider.notifier).close();
    }
  }

  void _invalidateAggregateViews() {
    _ref.invalidate(recentDocumentsProvider);
    _ref.invalidate(semanticResultsProvider);
    _ref.invalidate(calendarEventsProvider);
    _ref.invalidate(upcomingEventsProvider);
  }
}

final documentDeleterProvider = Provider<DocumentDeleter>(DocumentDeleter.new);
