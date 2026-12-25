import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show KeepAliveLink;

import '../../../app/app_messenger.dart';
import '../../../core/cache/app_cache.dart';
import '../../../core/clock/now.dart';
import '../../../core/connection/account_work.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/logging/log_redaction.dart';
import '../../../core/page_edits/pending_page_edits_store.dart';
import '../../../core/pinned_documents/pinned_documents_store.dart';
import '../../trash/data/trash_repository.dart';
import '../data/document_binary_cache.dart';
import '../data/document_pages_repository.dart';
import 'document_detail_controller.dart';
import 'document_invalidation.dart';
import 'document_selection.dart';
import 'pinned_documents_controller.dart';

/// The file whose pages the editor shows, read from the Instance each time
/// the editor opens: page numbers of an outdated copy would mean other
/// pages there. When the views of the Document still show another file,
/// they are refreshed. Fails without a connection.
final editableDocumentFileProvider = FutureProvider.autoDispose
    .family<EditableDocumentFile, int>((ref, id) async {
      final repository = ref.watch(documentPagesRepositoryProvider);
      if (repository == null) throw const UnreachableError();
      final loaded = await repository.loadFile(id);
      if (ref.mounted && ref.read(documentFileProvider(id).exists)) {
        final shown = ref.read(documentFileProvider(id)).value;
        if (shown != null && !listEquals(shown.bytes, loaded.file.bytes)) {
          ref.read(documentInvalidationProvider).documentFileChanged(id);
        }
      }
      return loaded;
    }, retry: (_, _) => null);

/// Where editing the pages of one Document stands.
enum PageEditPhase {
  /// Nothing is being saved.
  idle,

  /// The edited pages are on their way to the Instance.
  saving,

  /// The Instance processes the edited pages in its task queue
  /// (Paperless-ngx); the Document is reloaded once it is done.
  processing,
}

/// What saving edited pages came to.
sealed class PageEditSaveOutcome {
  const PageEditSaveOutcome();
}

/// Stored at once (Paperless-AI): the Document shows the edited pages.
/// [stored] goes back to [DocumentPageEditController.undo] when the user
/// asks to undo; [canUndo] says whether that is possible.
final class PageEditSaveStored extends PageEditSaveOutcome {
  const PageEditSaveStored(this.stored);

  final PageEditStored stored;

  bool get canUndo => stored.previousVersion != null;
}

/// Handed to the Instance's task queue (Paperless-ngx): the controller
/// follows it and tells the outcome through the [AppMessenger].
final class PageEditSaveQueued extends PageEditSaveOutcome {
  const PageEditSaveQueued();
}

/// The Instance did not answer: it may have saved the pages, or still do
/// so. The Document is refreshed once it changed.
final class PageEditSaveUnknown extends PageEditSaveOutcome {
  const PageEditSaveUnknown();
}

/// Not saved: [error] says why. Nothing changed on the Instance.
final class PageEditSaveFailed extends PageEditSaveOutcome {
  const PageEditSaveFailed(this.error);

  final Object error;
}

/// What splitting a Document came to.
sealed class PageSplitOutcome {
  const PageSplitOutcome();
}

/// The parts are new Documents [documents] (Paperless-AI), in their order.
final class PageSplitDone extends PageSplitOutcome {
  const PageSplitDone(this.documents);

  final List<int> documents;
}

/// Handed to the Instance's task queue (Paperless-ngx): the new Documents
/// appear once it is done. The controller follows the task when the
/// Instance named one and tells the outcome through the [AppMessenger].
final class PageSplitProcessing extends PageSplitOutcome {
  const PageSplitProcessing();
}

/// The Instance did not answer: it may have split the Document, or still
/// do so. The views of Documents were refreshed. With
/// [originalMayHaveChanged] the original may also be left with the edited
/// pages.
final class PageSplitUnknown extends PageSplitOutcome {
  const PageSplitUnknown({this.originalMayHaveChanged = false});

  final bool originalMayHaveChanged;
}

/// Not split: the Instance did not answer when it was to give the original
/// the edited pages first, and may have done so.
final class PageSplitPagesUnknown extends PageSplitOutcome {
  const PageSplitPagesUnknown();
}

/// Not split: [error] says why.
final class PageSplitFailed extends PageSplitOutcome {
  const PageSplitFailed(this.error);

  final Object error;
}

/// What undoing edited pages came to. [unknown]: the Instance did not
/// answer, so it may have undone them.
enum PageEditUndoOutcome { undone, failed, unknown }

/// How long to wait between two checks of an edit the Instance processes.
final pageEditCheckIntervalProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 2),
);

/// After this many checks the app stops waiting for the Instance (about five
/// minutes at the usual interval). A page edit is followed again on the next
/// start or Account switch.
const pageEditMaxChecks = 150;

/// An edit the Instance still works on this long after it was sent is given
/// up: its task got stuck there.
const pageEditGiveUpAfter = Duration(days: 7);

/// An edit whose task the Instance does not list, or whose Document or task
/// it no longer shows the user, is given up this long after it was sent. Its
/// queue lists a new task much sooner.
const pageEditGiveUpUnlistedAfter = Duration(hours: 1);

/// How long to wait between two checks whether a Document changed after
/// all, once the answer to an edit was lost.
final pageEditLostCheckIntervalProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 10),
);

/// After this many of those checks (about five minutes) the app stops
/// looking.
const pageEditLostMaxChecks = 30;

/// Completes with true once [account] is the active one, at once when it
/// is already; with false once it is signed out, as it never becomes active
/// again then, or [ref] is gone. Until then the ids and the repository of a
/// task started in [account] mean nothing here.
Future<bool> untilAccountActive(Ref ref, String account) async {
  if (!ref.mounted) return false;
  // Not [activeAccountIdProvider]: while disconnected that is the legacy
  // id, which [account] may have had.
  bool? resultFor(ConnectionStatus? status) => switch (status) {
    Connected(account: final active) when active.id == account => true,
    Connected(:final accounts) when accounts.any((a) => a.id == account) =>
      null,
    Connected() || Disconnected() => false,
    // Still loading.
    null => null,
  };
  final now = resultFor(ref.read(connectionControllerProvider).value);
  if (now != null) return now;
  final ended = Completer<bool>();
  void complete(bool value) {
    if (!ended.isCompleted) ended.complete(value);
  }

  // Not [Ref.listen]: that pauses while nobody shows the provider of [ref].
  final subscription = ref.container.listen(connectionControllerProvider, (
    _,
    connection,
  ) {
    if (resultFor(connection.value) case final result?) complete(result);
  });
  final removeListener = ref.onDispose(() => complete(false));
  final result = await ended.future;
  subscription.close();
  if (!ref.mounted) return false;
  removeListener();
  return result;
}

/// How [queued] on Document [documentId] of [account] ended, checked every
/// [pageEditCheckIntervalProvider] for at most [pageEditMaxChecks] times
/// ([PageEditRunning] when it had not ended by then); null once [account] is
/// signed out or [ref] is gone. Pauses while another Account is active and
/// goes on when the user returns, so it always ends in [account]. A failed
/// check goes to [onCheckFailed] and is checked again.
///
/// After each check the Instance answered without ending it, [giveUp] is
/// asked whether to stop checking; `listed` is false when the Instance
/// answered that it does not know the task or the Document, or does not show
/// them to the user. A check that failed for another reason, such as a lost
/// connection, a timeout or a server error, says nothing about the edit:
/// [giveUp] is not asked then.
Future<PageEditProgress?> checkPageTaskUntilDone(
  Ref ref,
  String account,
  int documentId,
  PageEditQueued queued, {
  required void Function(Object error) onCheckFailed,
  bool Function({required bool listed})? giveUp,
}) async {
  final interval = ref.read(pageEditCheckIntervalProvider);
  PageEditProgress progress = const PageEditRunning();
  for (var check = 0; check < pageEditMaxChecks; check++) {
    await Future<void>.delayed(interval);
    if (!await untilAccountActive(ref, account)) return null;
    // Read each time: an Account switch closes the earlier one.
    final repository = ref.read(documentPagesRepositoryProvider);
    if (repository == null) continue;
    try {
      progress = await repository.checkProgress(documentId, queued);
    } catch (error) {
      if (!ref.mounted) return null;
      // A failed check is not a failed edit: check again.
      onCheckFailed(error);
      final gone = error is NotFoundError || error is ForbiddenError;
      if (gone && (giveUp?.call(listed: false) ?? false)) break;
      continue;
    }
    if (progress case PageEditRunning(:final listed)) {
      if (giveUp?.call(listed: listed) ?? false) break;
    } else {
      break;
    }
  }
  return await untilAccountActive(ref, account) ? progress : null;
}

/// Waits until the Instance confirms that the Documents [ids], the originals
/// of a split or merge started as [work], are in the Trash, and tells
/// [DocumentInvalidation] of each.
///
/// Neither its answer nor a finished task confirms that: Paperless-ngx only
/// queues the new Documents then, and trashes the originals once it stored
/// them, or never when that fails. So the Trash is read every
/// [pageEditLostCheckIntervalProvider], at most [pageEditLostMaxChecks]
/// times, until it lists them; that a Document is not found proves nothing,
/// as a proxy in front of the Instance answers 404, too. Pauses while
/// another Account is active and ends once [work]'s is signed out or [ref]
/// is gone. Documents not listed by then, also those beyond the page
/// [TrashRepository.fetchTrash] reads, keep their pin and Document Chat.
Future<void> followTrashedOriginals(
  Ref ref,
  Iterable<int> ids, {
  required AccountWork work,
}) async {
  final account = work.accountId;
  if (account == null || !ref.mounted) return;
  final invalidation = ref.read(documentInvalidationProvider);
  final interval = ref.read(pageEditLostCheckIntervalProvider);
  final left = ids.toSet();
  for (var check = 0; check < pageEditLostMaxChecks; check++) {
    if (check > 0) await _waitWhileMounted(ref, interval);
    if (!await untilAccountActive(ref, account)) return;
    // Read each time: an Account switch closes the earlier one.
    final repository = ref.read(trashRepositoryProvider);
    if (repository == null) continue;
    final Set<int> trashed;
    try {
      final page = await repository.fetchTrash();
      trashed = left.intersection({for (final item in page.items) item.id});
    } on Object {
      // Without a connection, for example: check again.
      continue;
    }
    if (trashed.isEmpty) continue;
    await invalidation.documentsTrashed(trashed, work: work);
    left.removeAll(trashed);
    if (left.isEmpty) return;
  }
}

/// Waits [duration]; ends early once [ref] is disposed.
Future<void> _waitWhileMounted(Ref ref, Duration duration) async {
  if (!ref.mounted) return;
  final done = Completer<void>();
  final timer = Timer(duration, done.complete);
  final removeListener = ref.onDispose(() {
    timer.cancel();
    if (!done.isCompleted) done.complete();
  });
  await done.future;
  if (ref.mounted) removeListener();
}

/// How far the file of a followed edit was shown.
enum _Shown {
  /// Not at all: it could not be read, or the Account was left.
  no,

  /// The device failed: its offline copy or cache may hold the old pages.
  notStored,

  /// Everywhere, the offline copy included.
  yes,
}

/// One Document of one Account: the same id is another Document in another
/// Account.
typedef AccountDocument = ({String account, int id});

/// Saves the edited pages of one Document, follows the Instance until the
/// Document holds them and undoes an edit (Paperless-AI). Kept while it
/// follows an edit, even after the editor and the Document closed, so the
/// outcome is told wherever the user is; while another Account is active,
/// once the user returns. Signing out of the Account ends it.
class DocumentPageEditController extends Notifier<PageEditPhase> {
  DocumentPageEditController(AccountDocument document)
    : account = document.account,
      documentId = document.id;

  /// The Account the Document belongs to.
  final String account;

  final int documentId;

  /// Counts the edits, so [_watchAfterLostAnswer] ends with the next one.
  int _edits = 0;

  @override
  PageEditPhase build() => PageEditPhase.idle;

  /// Makes [pages] the pages of the Document. Returns once the Instance
  /// stored them or took them into its task queue; a queued edit is
  /// followed in the background ([PageEditPhase.processing]). [revision]
  /// is that of the file edited: fails with [DocumentFileChangedError]
  /// when the Document holds another one by now.
  Future<PageEditSaveOutcome> save(
    List<PageEdit> pages, {
    String? revision,
  }) async {
    final repository = ref.read(documentPagesRepositoryProvider);
    if (repository == null || !_isActive) {
      return PageEditSaveFailed(StateError('Not connected'));
    }
    if (state != PageEditPhase.idle) {
      return PageEditSaveFailed(StateError('Already saving'));
    }
    final keep = ref.keepAlive();
    _edits++;
    state = PageEditPhase.saving;
    final PageEditResult result;
    try {
      result = await repository.editPages(
        documentId,
        pages,
        revision: revision,
      );
    } on PageAnswerLost catch (error) {
      _log('No answer to editing pages', error.cause);
      _watchAfterLostAnswer(revision);
      if (ref.mounted) state = PageEditPhase.idle;
      keep.close();
      return const PageEditSaveUnknown();
    } catch (error) {
      if (ref.mounted) state = PageEditPhase.idle;
      keep.close();
      return PageEditSaveFailed(error);
    }
    switch (result) {
      case PageEditStored():
        await _showEdited(repository);
        if (ref.mounted) state = PageEditPhase.idle;
        keep.close();
        return PageEditSaveStored(result);
      case final PageEditQueued queued:
        state = PageEditPhase.processing;
        // Kept for a restart before the Instance is done.
        final since = ref.read(nowProvider)();
        await _pending(
          (store) => store.add(
            PendingPageEdit(
              documentId: documentId,
              taskId: queued.taskId,
              archiveChecksum: queued.archiveChecksum,
              since: since,
            ),
          ),
        );
        if (ref.mounted) {
          unawaited(_followToEnd(queued, since: since, keep: keep));
        }
        return const PageEditSaveQueued();
    }
  }

  /// Makes each of [parts] a new Document with the metadata of this one;
  /// with [deleteOriginal] this one then goes to the Trash. [revision] is
  /// checked as by [save].
  Future<PageSplitOutcome> split(
    List<List<PageEdit>> parts, {
    required bool deleteOriginal,
    String? revision,
  }) async {
    final repository = ref.read(documentPagesRepositoryProvider);
    if (repository == null || !_isActive) {
      return PageSplitFailed(StateError('Not connected'));
    }
    if (state != PageEditPhase.idle) {
      return PageSplitFailed(StateError('Already saving'));
    }
    final work = AccountWork.start(ref);
    final invalidation = ref.read(documentInvalidationProvider);
    final keep = ref.keepAlive();
    _edits++;
    state = PageEditPhase.saving;
    final PageSplitResult result;
    try {
      result = await repository.splitPages(
        documentId,
        parts,
        deleteOriginal: deleteOriginal,
        revision: revision,
      );
    } on PageSplitOriginalChanged catch (error) {
      final cause = error.cause;
      if (cause is PageAnswerLost) {
        // The original may have been left with the turned pages.
        _log('No answer to splitting the Document', cause.cause);
        _watchAfterLostAnswer(revision);
        if (deleteOriginal && error.splitSent) _followOriginal(work);
      } else {
        await _showEdited(repository);
        _reloadEditor();
      }
      if (ref.mounted) state = PageEditPhase.idle;
      keep.close();
      if (cause is! PageAnswerLost) return PageSplitFailed(cause);
      return error.splitSent
          ? const PageSplitUnknown(originalMayHaveChanged: true)
          : const PageSplitPagesUnknown();
    } on PageAnswerLost catch (error) {
      _log('No answer to splitting the Document', error.cause);
      if (_isActive) _showSplitUnknown(deleteOriginal: deleteOriginal);
      if (deleteOriginal) _followOriginal(work);
      if (ref.mounted) state = PageEditPhase.idle;
      keep.close();
      return const PageSplitUnknown();
    } catch (error) {
      // Nothing changed on the Instance: the file on the device stays.
      if (ref.mounted) state = PageEditPhase.idle;
      keep.close();
      return PageSplitFailed(error);
    }
    switch (result) {
      case PageSplitStored(:final documents, :final originalChanged):
        // Paperless-AI answers once the original is in the Trash.
        if (work.isActive) invalidation.documentsAdded();
        if (deleteOriginal) {
          await invalidation.documentsTrashed([documentId], work: work);
        }
        if (originalChanged) await _showEdited(repository);
        if (ref.mounted) state = PageEditPhase.idle;
        keep.close();
        return PageSplitDone(documents);
      case PageSplitQueued(:final queued) when queued.taskId == null:
        // No task to follow: the new Documents appear once processed, and
        // an original to be trashed leaves the list now.
        _showSplit(work, deleteOriginal: deleteOriginal);
        state = PageEditPhase.idle;
        keep.close();
        return const PageSplitProcessing();
      case PageSplitQueued(:final queued):
        state = PageEditPhase.processing;
        unawaited(
          _followSplit(
            queued,
            work,
            count: parts.length,
            deleteOriginal: deleteOriginal,
          ).whenComplete(keep.close),
        );
        return const PageSplitProcessing();
    }
  }

  /// Makes the version current again that was current before [stored].
  Future<PageEditUndoOutcome> undo(PageEditStored stored) async {
    final repository = ref.read(documentPagesRepositoryProvider);
    if (repository == null || !_isActive || state != PageEditPhase.idle) {
      return PageEditUndoOutcome.failed;
    }
    final keep = ref.keepAlive();
    _edits++;
    state = PageEditPhase.saving;
    try {
      await repository.undo(documentId, stored);
      await _showEdited(repository);
      _reloadEditor();
      return PageEditUndoOutcome.undone;
    } on PageAnswerLost catch (error) {
      _log('No answer to undoing edited pages', error.cause);
      _watchAfterLostAnswer(null);
      return PageEditUndoOutcome.unknown;
    } catch (error) {
      _log('Failed to undo editing pages', error);
      return PageEditUndoOutcome.failed;
    } finally {
      if (ref.mounted) state = PageEditPhase.idle;
      keep.close();
    }
  }

  /// Follows [edit], which the Instance still processed when the app was
  /// closed, to its end. Does nothing while an edit is under way.
  Future<void> resume(PendingPageEdit edit) async {
    if (!_isActive || state != PageEditPhase.idle) return;
    final keep = ref.keepAlive();
    _edits++;
    state = PageEditPhase.processing;
    final since = edit.since ?? ref.read(nowProvider)();
    if (edit.since == null) {
      await _pending((store) => store.add(edit.withSince(since)));
    }
    if (!ref.mounted) return;
    await _followToEnd(
      PageEditQueued(
        taskId: edit.taskId,
        archiveChecksum: edit.archiveChecksum,
      ),
      since: since,
      keep: keep,
    );
  }

  /// Changes the stored edits of [account]. A failure only means that a
  /// restart does not follow the edit, or follows it once more.
  Future<void> _pending(
    Future<void> Function(PendingPageEditsStore store) change,
  ) async {
    try {
      await change(ref.read(pendingPageEditsStoreForAccountProvider(account)));
    } on Object catch (error) {
      if (ref.mounted) _log('Failed to store a page edit', error);
    }
  }

  /// Runs [_follow]; the Document can be edited again and [keep] is closed
  /// however it ends. A failure on the device, such as a storage that cannot
  /// be written, is only logged: the edit stays pending, so the next start
  /// or Account switch follows it again.
  Future<void> _followToEnd(
    PageEditQueued queued, {
    required DateTime since,
    required KeepAliveLink keep,
  }) async {
    try {
      await _follow(queued, since: since);
    } on Object catch (error) {
      if (ref.mounted) _log('Failed to show the edited pages', error);
    } finally {
      if (ref.mounted) state = PageEditPhase.idle;
      keep.close();
    }
  }

  /// Checks [queued], sent at [since], until the Instance is done with it,
  /// then shows the edited Document and tells the user how it went.
  ///
  /// When the checks end first, the file on the device stays, and the edit
  /// is followed again on the next start or Account switch, until it is
  /// given up ([pageEditGiveUpAfter], [pageEditGiveUpUnlistedAfter]). For an
  /// edit without a task the file is read once then: the Instance may have
  /// made an archived PDF with the same checksum, which looks unfinished. One
  /// whose checks kept failing is given up after [pageEditGiveUpAfter] too,
  /// provided the Document can be read. Without any answer the user is told
  /// nothing: how far the Instance got is unknown then.
  ///
  /// An edit whose pages the device could not store stays pending as well,
  /// for at most [pageEditGiveUpAfter].
  Future<void> _follow(PageEditQueued queued, {required DateTime since}) async {
    final messenger = ref.read(appMessengerProvider);
    final now = ref.read(nowProvider);
    bool isPast(Duration limit) => now().difference(since) >= limit;
    var givenUp = false;
    var answered = false;
    final progress = await _progressOf(
      queued,
      giveUp: ({required listed}) {
        // Only asked after a check the Instance answered.
        answered = true;
        return givenUp = isPast(
          listed ? pageEditGiveUpAfter : pageEditGiveUpUnlistedAfter,
        );
      },
    );
    if (progress == null) return;
    final repository = ref.read(documentPagesRepositoryProvider);
    // After reading the file: the user left the Account and is back, and
    // [resume] did nothing as this was still under way.
    bool missedResume() =>
        _isActive &&
        !identical(ref.read(documentPagesRepositoryProvider), repository);
    bool isOver(_Shown shown) => switch (shown) {
      _Shown.no => false,
      _Shown.notStored => isPast(pageEditGiveUpAfter),
      _Shown.yes => true,
    };
    switch (progress) {
      case PageEditDone():
        final shown = await _showFollowed();
        if (shown == _Shown.no) return;
        messenger.show((l10n) => l10n.editPagesSaved, waitForCurrent: true);
        if (!isOver(shown)) return;
      case PageEditFailed(:final message):
        _log('The Instance could not edit the pages', message);
        messenger.show(
          (l10n) => message == null
              ? l10n.editPagesProcessingFailed
              : l10n.editPagesProcessingFailedWithReason(message),
          waitForCurrent: true,
        );
      case PageEditRunning() when givenUp || isPast(pageEditGiveUpAfter):
        _log('Gave up following edited pages', null);
        final shown = await _showServed();
        if (!ref.mounted) return;
        if (!isOver(shown)) {
          if (missedResume()) return _follow(queued, since: since);
          return;
        }
      case PageEditRunning():
        if (answered && queued.taskId == null) {
          await _showServed();
          if (!ref.mounted) return;
          if (missedResume()) return _follow(queued, since: since);
        }
        if (answered && _isActive) {
          messenger.show(
            (l10n) => l10n.editPagesStillProcessing,
            waitForCurrent: true,
          );
        }
        return;
    }
    await _pending((store) => store.remove(documentId));
  }

  /// Shows the file the Instance serves now, for an edit not known to be
  /// done: it may have ended unnoticed. Unlike [_showEdited], keeps the file
  /// and offline copy on the device when it cannot be read, and changes
  /// nothing when they are that file already. [_Shown.yes] also when the
  /// Document is gone, as there is nothing left to show.
  Future<_Shown> _showServed() async {
    final repository = ref.read(documentPagesRepositoryProvider);
    if (repository == null) return _Shown.no;
    final cache = ref.read(appCacheProvider);
    final cached = await cache.readDocumentFile(documentId);
    final Uint8List file;
    try {
      file = (await repository.loadFile(documentId)).file.bytes;
    } on Object catch (error) {
      if (error is NotFoundError || error is ForbiddenError) return _Shown.yes;
      if (ref.mounted) _log('Failed to read the Document', error);
      return _Shown.no;
    }
    final changed = cached == null || !listEquals(cached, file);
    // It may show the old first page, also when no file was cached.
    if (changed) await cache.removeDocumentThumbnail(documentId);
    if (!_isActive) return _Shown.no;
    final same = !changed && await _isOfflineCopy(file);
    if (!_isActive) return _Shown.no;
    if (same) return _Shown.yes;
    final refreshed = await _showFile(file);
    if (!_isActive) return _Shown.no;
    _reloadEditor();
    return refreshed ? _Shown.yes : _Shown.notStored;
  }

  /// Whether [file] is what a pin of the Document keeps offline, or there is
  /// no pin.
  Future<bool> _isOfflineCopy(Uint8List file) async {
    final store = ref.read(pinnedDocumentsStoreProvider);
    try {
      final pins = await store.readAll();
      if (!pins.any((pin) => pin.documentId == documentId)) return true;
      final kept = await store.readFile(documentId);
      return kept != null && listEquals(kept, file);
    } on Object {
      return false;
    }
  }

  /// [_showEdited] for an edit that was followed: done again when the user
  /// returns after an Account switch cut it off. [_Shown.no] only once
  /// [account] is signed out or this is disposed.
  Future<_Shown> _showFollowed() async {
    while (await untilAccountActive(ref, account)) {
      final repository = ref.read(documentPagesRepositoryProvider);
      if (repository == null) return _Shown.no;
      final refreshed = await _showEdited(repository);
      if (!_isActive) continue;
      _reloadEditor();
      return refreshed ? _Shown.yes : _Shown.notStored;
    }
    return _Shown.no;
  }

  /// Checks [queued] until the Instance is done with the split, then
  /// refreshes the views of Documents and tells how it went.
  Future<void> _followSplit(
    PageEditQueued queued,
    AccountWork work, {
    required int count,
    required bool deleteOriginal,
  }) async {
    final messenger = ref.read(appMessengerProvider);
    final progress = await _progressOf(queued);
    if (progress == null) return;
    switch (progress) {
      case PageEditDone():
        _showSplit(work, deleteOriginal: deleteOriginal);
        messenger.show(
          (l10n) => l10n.editPagesSplitDone(count),
          waitForCurrent: true,
        );
      case PageEditFailed(:final message):
        _log('The Instance could not split the Document', message);
        messenger.show(
          (l10n) => message == null
              ? l10n.editPagesSplitFailed
              : l10n.editPagesSplitFailedWithReason(message),
          waitForCurrent: true,
        );
      case PageEditRunning():
        messenger.show(
          (l10n) => l10n.editPagesSplitProcessing,
          waitForCurrent: true,
        );
    }
    state = PageEditPhase.idle;
  }

  /// The Instance took the split into its task queue or finished that task:
  /// the new Documents show in the list, and an original to be trashed
  /// leaves it. The views stay as they are once [account] is no longer the
  /// active one.
  void _showSplit(AccountWork work, {required bool deleteOriginal}) {
    if (!ref.mounted) return;
    final invalidation = ref.read(documentInvalidationProvider);
    if (_isActive) invalidation.documentsAdded();
    if (!deleteOriginal) return;
    invalidation.documentsLeaving([documentId], work: work);
    _followOriginal(work);
  }

  /// Cleans up after the original of a split once it is in the Trash; see
  /// [followTrashedOriginals].
  void _followOriginal(AccountWork work) {
    if (!ref.mounted) return;
    final keep = ref.keepAlive();
    unawaited(
      followTrashedOriginals(ref, [
        documentId,
      ], work: work).whenComplete(keep.close),
    );
  }

  /// The Document may be split and in the Trash: its detail and every view
  /// of Documents show what the Instance holds now. An original that was
  /// to be trashed is closed, so the Document list shows.
  void _showSplitUnknown({required bool deleteOriginal}) {
    ref.read(documentInvalidationProvider).documentsChanged([documentId]);
    // Reading a selection nobody shows would only create it.
    if (deleteOriginal &&
        ref.read(documentSelectionProvider.exists) &&
        ref.read(documentSelectionProvider) == documentId) {
      ref.read(documentSelectionProvider.notifier).close();
    }
  }

  /// Whether [account] is the active one: the same id is another Document
  /// in another Account.
  bool get _isActive =>
      ref.mounted && ref.read(activeAccountIdProvider) == account;

  /// After a lost answer: refreshes the views of Documents now and, in the
  /// background, the Document's file each time the Instance holds another
  /// one than [revision]. Until then the file on the device is still the
  /// right one and stays, also offline. With [revision] null the file is
  /// read once in any case. Ends with the next edit, an Account switch or
  /// after [pageEditLostMaxChecks].
  void _watchAfterLostAnswer(String? revision) {
    if (!_isActive) return;
    ref.read(documentInvalidationProvider).documentsChanged([documentId]);
    final keep = ref.keepAlive();
    unawaited(_watch(revision).whenComplete(keep.close));
  }

  Future<void> _watch(String? revision) async {
    final edit = _edits;
    bool current() => _isActive && _edits == edit;
    final interval = ref.read(pageEditLostCheckIntervalProvider);
    var known = revision;
    for (var check = 0; check < pageEditLostMaxChecks; check++) {
      if (check > 0) await _waitWhileMounted(ref, interval);
      if (!current()) return;
      final repository = ref.read(documentPagesRepositoryProvider);
      if (repository == null) continue;
      final String? now;
      try {
        now = await repository.readRevision(documentId);
      } on NotFoundError {
        // In the Trash.
        return;
      } on Object {
        // Without a connection, for example: check again.
        continue;
      }
      if (!current()) return;
      if (now == null || now == known) continue;
      known = now;
      await _showEdited(repository);
      _reloadEditor();
    }
  }

  Future<PageEditProgress?> _progressOf(
    PageEditQueued queued, {
    bool Function({required bool listed})? giveUp,
  }) => checkPageTaskUntilDone(
    ref,
    account,
    documentId,
    queued,
    giveUp: giveUp,
    onCheckFailed: (error) => _log('Failed to check edited pages', error),
  );

  /// An editor open on the Document (again) reads the file that changed.
  void _reloadEditor() {
    if (!_isActive) return;
    ref.invalidate(editableDocumentFileProvider(documentId));
  }

  /// Reads the file again and refreshes every view of the Document, a
  /// pinned Document's offline copy included: replaced by the file just
  /// read, or dropped when it could not be read, so the old pages are not
  /// shown (or edited) again. Leaves the views and offline copies alone
  /// once [account] is no longer the active one.
  ///
  /// Never fails, as the Instance did change the Document: a failure on the
  /// device, such as a storage that cannot be written, is only logged. False
  /// when the cache or the offline copy may still hold the old pages.
  Future<bool> _showEdited(DocumentPagesRepository repository) async {
    final Uint8List? file;
    try {
      file = await repository.refreshFiles(documentId);
    } on Object catch (error) {
      if (ref.mounted) _log('Failed to show the edited pages', error);
      // The offline copy is stored elsewhere and may still be refreshed.
      await _showFile(await _readFile(repository));
      return false;
    }
    return _showFile(file);
  }

  /// The file the Instance serves now; null when it cannot be read or
  /// [account] is no longer the active one.
  Future<Uint8List?> _readFile(DocumentPagesRepository repository) async {
    if (!_isActive) return null;
    try {
      return (await repository.loadFile(documentId)).file.bytes;
    } on Object {
      return null;
    }
  }

  /// Refreshes every view of the Document and the offline copy to [file],
  /// just read from the Instance; see [_showEdited]. The offline copy comes
  /// first, as the views may read it.
  Future<bool> _showFile(Uint8List? file) async {
    if (!_isActive) return false;
    var refreshed = true;
    try {
      await _refreshOfflineCopy(file);
    } on Object catch (error) {
      refreshed = false;
      if (ref.mounted) _log('Failed to refresh the offline copy', error);
    }
    if (!_isActive) return false;
    ref.read(documentInvalidationProvider).documentFileChanged(documentId);
    return refreshed;
  }

  Future<void> _refreshOfflineCopy(Uint8List? file) async {
    // Just after the start or an Account switch they may still load.
    await ref.read(pinnedDocumentsProvider.future);
    if (!_isActive) return;
    if (ref.read(pinnedDocumentProvider(documentId)) == null) return;
    final pins = ref.read(pinnedDocumentsProvider.notifier);
    if (file == null) {
      _log('Failed to read the edited file', null);
      await pins.dropOfflineCopy(documentId);
      return;
    }
    await pins.replaceOfflineCopy(documentId, file);
  }

  void _log(String message, Object? error) => unawaited(
    ref
        .read(appLoggerProvider)
        .warning(
          'pages',
          message,
          detail: error == null ? null : describeErrorForLog(error),
        ),
  );
}

/// The page editing of one Document of an Account.
final documentPageEditProvider = NotifierProvider.autoDispose
    .family<DocumentPageEditController, PageEditPhase, AccountDocument>(
      DocumentPageEditController.new,
    );

/// Follows the page edits the active Account's Instance still processed
/// when the app was closed. Watched by the app as long as it runs; looks
/// again whenever an Account is connected or switched to.
final pageEditResumeProvider = Provider<void>((ref) {
  if (ref.watch(documentPagesRepositoryProvider) == null) return;
  final account = ref.watch(activeAccountIdProvider);
  final store = ref.watch(pendingPageEditsStoreForAccountProvider(account));
  Future<void> resume() async {
    final List<PendingPageEdit> edits;
    try {
      edits = await store.read();
    } on Object {
      // Unreadable settings must not stop the app.
      return;
    }
    if (!ref.mounted) return;
    for (final edit in edits) {
      final document = (account: account, id: edit.documentId);
      unawaited(
        ref.read(documentPageEditProvider(document).notifier).resume(edit),
      );
    }
  }

  unawaited(resume());
});
