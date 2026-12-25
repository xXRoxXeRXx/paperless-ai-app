import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_messenger.dart';
import '../../../core/connection/account_work.dart';
import '../../../core/instance/instance_error.dart';
import '../../chat/presentation/chat_history_controller.dart';
import '../data/documents_repository.dart';
import 'document_delete_feedback.dart';
import 'document_invalidation.dart';
import 'pinned_documents_controller.dart';

/// Outcome of deleting several Documents at once.
class BatchDeleteResult {
  const BatchDeleteResult({
    this.deleted = const [],
    this.failed = const [],
    this.unknown = const [],
    this.notAttempted = const [],
    this.lastError,
    this.cutOff = false,
  });

  /// The Instance confirmed that these are deleted.
  final List<int> deleted;

  /// The Instance did not delete these.
  final List<int> failed;

  /// The request for these ran when the delete was cut off, and its answer
  /// was lost: they may be deleted.
  final List<int> unknown;

  /// Never asked for, as the delete was cut off before.
  final List<int> notAttempted;

  final Object? lastError;

  /// The user switched Accounts, signed out or signed in again before the
  /// delete ended. [DocumentDeleter] already told what there is to tell.
  final bool cutOff;

  int get total =>
      deleted.length + failed.length + unknown.length + notAttempted.length;
  bool get allSucceeded => deleted.length == total;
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

/// The Account changed while the request ran. [DocumentDeleter] already told
/// what there is to tell; nothing is to be shown or closed for it.
final class DocumentDeleteCutOff extends DocumentDeleteOutcome {
  const DocumentDeleteCutOff();
}

/// Permanently deletes Documents on the Instance and cleans up every piece
/// of local state derived from them: every view showing them (through
/// [DocumentInvalidation]), their Document Chat and their pin.
///
/// A delete belongs to the Account it was asked for in ([AccountWork]):
/// after an Account switch nothing more is deleted, and the user is told
/// once how far it got.
class DocumentDeleter {
  DocumentDeleter(this._ref);

  final Ref _ref;

  /// Deletes Document [id]; a failure is returned, never thrown.
  Future<DocumentDeleteOutcome> delete(int id) async {
    final result = await deleteAll([id]);
    if (result.cutOff) return const DocumentDeleteCutOff();
    if (result.allSucceeded) return const DocumentDeleted();
    return DocumentDeleteFailed(result.lastError!);
  }

  /// Deletes each Document in [ids] best-effort: every Document that
  /// succeeds is removed from the views right away, failures do not stop the
  /// remaining deletions, and the aggregate views are invalidated once at
  /// the end. The Document Chats and pins are deleted in the background, as
  /// that can wait for a background run.
  Future<BatchDeleteResult> deleteAll(List<int> ids) async {
    final work = AccountWork.start(_ref);
    final repository = work.read(documentsRepositoryProvider);
    if (repository == null) {
      return BatchDeleteResult(
        failed: ids,
        lastError: StateError('Not connected'),
      );
    }
    final deleted = <int>[];
    final failed = <int>[];
    final unknown = <int>[];
    final notAttempted = <int>[];
    Object? lastError;
    var forgotten = Future<void>.value();
    final batch = _ref.read(documentInvalidationProvider).removalBatch();
    for (final id in ids) {
      if (work.isCutOff) {
        notAttempted.add(id);
        continue;
      }
      try {
        await repository.deleteDocument(id);
      } catch (error) {
        final answered = error is InstanceError && !error.answerLost;
        (work.isCutOff && !answered ? unknown : failed).add(id);
        lastError = error;
        continue;
      }
      deleted.add(id);
      if (work.isActive) batch.removed(id);
      forgotten = forgotten.then((_) => _forget(id, work));
    }
    unawaited(forgotten);
    if (work.isActive) batch.finish();
    final result = BatchDeleteResult(
      deleted: deleted,
      failed: failed,
      unknown: unknown,
      notAttempted: notAttempted,
      lastError: lastError,
      cutOff: work.isCutOff,
    );
    if (result.cutOff) _tellCutOff(result, work);
    return result;
  }

  /// Deletes the Document Chat and the pin of the deleted Document [id] in
  /// the Account of [work], also when another one is active by now.
  Future<void> _forget(int id, AccountWork work) async {
    try {
      await _ref
          .read(chatHistoryProvider.notifier)
          .delete(DocumentChatKey(id), work: work);
    } catch (_) {
      // The Document is gone either way; a Document Chat left on the
      // device is harmless.
    }
    try {
      await _ref.read(pinnedDocumentsProvider.notifier).unpin(id, work: work);
    } catch (_) {
      // Best-effort, too.
    }
  }

  /// Tells how far a delete cut off got, unless every Document is deleted
  /// or its Account is signed out.
  void _tellCutOff(BatchDeleteResult result, AccountWork work) {
    final account = work.account;
    if (account == null || result.allSucceeded) return;
    _ref
        .read(appMessengerProvider)
        .show(
          (l10n) => cutOffDeleteMessage(l10n, result, account),
          waitForCurrent: true,
        );
  }
}

final documentDeleterProvider = Provider<DocumentDeleter>(DocumentDeleter.new);
