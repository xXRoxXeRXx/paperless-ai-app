import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_messenger.dart';
import '../../../core/connection/account_work.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/logging/log_redaction.dart';
import '../data/document_pages_repository.dart';
import 'document_invalidation.dart';
import 'document_page_edit_controller.dart';

/// What merging Documents came to.
sealed class MergeOutcome {
  const MergeOutcome();
}

/// The merged Document is [documentId] (Paperless-AI).
final class MergeDone extends MergeOutcome {
  const MergeDone(this.documentId);

  final int documentId;
}

/// Handed to the Instance's task queue (Paperless-ngx): the merged
/// Document appears once it is done. The controller follows the task when
/// the Instance named one and tells the outcome through the [AppMessenger].
final class MergeProcessing extends MergeOutcome {
  const MergeProcessing();
}

/// The Instance did not answer: it may have merged the Documents, or still
/// do so. The views of Documents were refreshed.
final class MergeUnknown extends MergeOutcome {
  const MergeUnknown();
}

/// Not merged: [error] says why.
final class MergeFailed extends MergeOutcome {
  const MergeFailed(this.error);

  final Object error;
}

/// Merges selected Documents into one and follows the Instance until it is
/// done. The state says whether a merge is under way; kept while it
/// follows one, so the outcome is told wherever the user is; while another
/// Account is active, once the user returns. Signing out of the Account
/// ends it.
class DocumentMergeController extends Notifier<bool> {
  DocumentMergeController(this.account);

  /// The Account whose Documents are merged.
  final String account;

  @override
  bool build() => false;

  /// Merges [ids], in this order, into one new Document; [title] names it
  /// where the Instance takes one. With [deleteOriginals] the Documents
  /// then go to the Trash.
  Future<MergeOutcome> merge(
    List<int> ids, {
    String? title,
    required bool deleteOriginals,
  }) async {
    final repository = ref.read(documentPagesRepositoryProvider);
    if (repository == null || !_isActive) {
      return MergeFailed(StateError('Not connected'));
    }
    if (state) return MergeFailed(StateError('Already merging'));
    final work = AccountWork.start(ref);
    final invalidation = ref.read(documentInvalidationProvider);
    final keep = ref.keepAlive();
    state = true;
    final PageMergeResult result;
    try {
      result = await repository.mergeDocuments(
        ids,
        title: title,
        deleteOriginals: deleteOriginals,
      );
    } on PageAnswerLost catch (error) {
      _log('No answer to merging', error.cause);
      // The originals may be in the Trash. In another Account the ids are
      // other Documents.
      if (_isActive) invalidation.documentsChanged(ids);
      if (deleteOriginals) _followOriginals(ids, work);
      if (ref.mounted) state = false;
      keep.close();
      return const MergeUnknown();
    } catch (error) {
      if (ref.mounted) state = false;
      keep.close();
      return MergeFailed(error);
    }
    switch (result) {
      case PageMergeStored(:final documentId):
        // Paperless-AI answers once the originals are in the Trash.
        if (work.isActive) invalidation.documentsAdded();
        if (deleteOriginals) {
          await invalidation.documentsTrashed(ids, work: work);
        }
        if (ref.mounted) state = false;
        keep.close();
        return MergeDone(documentId);
      case PageMergeQueued(:final queued) when queued.taskId == null:
        // No task to follow: the merged Document appears once processed.
        _showMerged(ids, work, deleteOriginals: deleteOriginals);
        state = false;
        keep.close();
        return const MergeProcessing();
      case PageMergeQueued(:final queued):
        unawaited(
          _follow(
            ids,
            queued,
            work,
            deleteOriginals: deleteOriginals,
          ).whenComplete(keep.close),
        );
        return const MergeProcessing();
    }
  }

  bool get _isActive =>
      ref.mounted && ref.read(activeAccountIdProvider) == account;

  /// Checks [queued] until the Instance is done, then refreshes the views
  /// of Documents and tells how it went.
  Future<void> _follow(
    List<int> ids,
    PageEditQueued queued,
    AccountWork work, {
    required bool deleteOriginals,
  }) async {
    final messenger = ref.read(appMessengerProvider);
    final progress = await checkPageTaskUntilDone(
      ref,
      account,
      ids.first,
      queued,
      onCheckFailed: (error) => _log('Failed to check the merge', error),
    );
    if (progress == null) return;
    switch (progress) {
      case PageEditDone():
        _showMerged(ids, work, deleteOriginals: deleteOriginals);
        messenger.show((l10n) => l10n.mergeDone, waitForCurrent: true);
      case PageEditFailed(:final message):
        _log('The Instance could not merge the Documents', message);
        messenger.show(
          (l10n) => message == null
              ? l10n.mergeFailed
              : l10n.mergeFailedWithReason(message),
          waitForCurrent: true,
        );
      case PageEditRunning():
        messenger.show((l10n) => l10n.mergeProcessing, waitForCurrent: true);
    }
    if (ref.mounted) state = false;
  }

  /// The Instance took the merge into its task queue or finished that task:
  /// the merged Document shows in the list, and originals to be trashed
  /// leave it. The views stay as they are once [account] is no longer the
  /// active one: the ids are other Documents there.
  void _showMerged(
    List<int> ids,
    AccountWork work, {
    required bool deleteOriginals,
  }) {
    if (!ref.mounted) return;
    final invalidation = ref.read(documentInvalidationProvider);
    if (_isActive) invalidation.documentsAdded();
    if (!deleteOriginals) return;
    invalidation.documentsLeaving(ids, work: work);
    _followOriginals(ids, work);
  }

  /// Cleans up after the originals [ids] once they are in the Trash; see
  /// [followTrashedOriginals].
  void _followOriginals(List<int> ids, AccountWork work) {
    if (!ref.mounted) return;
    final keep = ref.keepAlive();
    unawaited(
      followTrashedOriginals(ref, ids, work: work).whenComplete(keep.close),
    );
  }

  void _log(String message, Object? error) => unawaited(
    ref
        .read(appLoggerProvider)
        .warning(
          'merge',
          message,
          detail: error == null ? null : describeErrorForLog(error),
        ),
  );
}

/// Merging selected Documents of an Account, by its id.
final documentMergeProvider = NotifierProvider.autoDispose
    .family<DocumentMergeController, bool, String>(DocumentMergeController.new);
