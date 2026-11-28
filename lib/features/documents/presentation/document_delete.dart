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

/// Cleans up local list state, dependent views, open detail selection and
/// local chat history after Document [id] has already been deleted on the
/// Instance.
Future<void> finishDocumentDelete(WidgetRef ref, int id) async {
  _removeSingleFromState(ref, id);
  _invalidateAggregateViews(ref);
  await ref.read(chatHistoryProvider.notifier).delete(DocumentChatKey(id));
}

/// Permanently deletes Document [id] on the Instance and cleans up all
/// local state derived from it.
Future<void> deleteDocumentAndCleanup(WidgetRef ref, int id) async {
  final repository = ref.read(documentsRepositoryProvider);
  if (repository == null) throw StateError('Not connected');
  await repository.deleteDocument(id);
  if (!ref.context.mounted) return;
  await finishDocumentDelete(ref, id);
}

/// Permanently deletes each Document in [ids] best-effort: every Document
/// that succeeds is removed from the list immediately, failures do not stop
/// the remaining deletions, and shared views are invalidated once at the end.
Future<BatchDeleteResult> deleteDocumentsBatch(
  WidgetRef ref,
  List<int> ids,
) async {
  final repository = ref.read(documentsRepositoryProvider);
  if (repository == null) throw StateError('Not connected');
  final deleted = <int>[];
  final failed = <int>[];
  Object? lastError;

  for (final id in ids) {
    try {
      await repository.deleteDocument(id);
      deleted.add(id);
      if (ref.context.mounted) {
        _removeSingleFromState(ref, id);
        await ref
            .read(chatHistoryProvider.notifier)
            .delete(DocumentChatKey(id));
      }
    } catch (error) {
      failed.add(id);
      lastError = error;
    }
  }

  if (deleted.isNotEmpty && ref.context.mounted) {
    _invalidateAggregateViews(ref);
  }
  return BatchDeleteResult(
    deleted: deleted,
    failed: failed,
    lastError: lastError,
  );
}

void _removeSingleFromState(WidgetRef ref, int id) {
  ref.read(documentListProvider.notifier).removeDocument(id);
  ref.invalidate(documentDetailProvider(id));
  ref.invalidate(documentFileProvider(id));
  ref.invalidate(documentThumbnailProvider(id));
  if (ref.read(documentSelectionProvider) == id) {
    ref.read(documentSelectionProvider.notifier).close();
  }
}

void _invalidateAggregateViews(WidgetRef ref) {
  ref.invalidate(recentDocumentsProvider);
  ref.invalidate(semanticResultsProvider);
  ref.invalidate(calendarEventsProvider);
  ref.invalidate(upcomingEventsProvider);
}
