import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_messenger.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/logging/log_redaction.dart';
import '../data/document_pages_repository.dart';
import 'document_detail_controller.dart';
import 'document_invalidation.dart';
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

/// Not split: [error] says why.
final class PageSplitFailed extends PageSplitOutcome {
  const PageSplitFailed(this.error);

  final Object error;
}

/// How long to wait between two checks of an edit the Instance processes.
final pageEditCheckIntervalProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 2),
);

/// After this many checks the app stops waiting for the Instance and shows
/// the Document as it is then (about five minutes at the usual interval).
const pageEditMaxChecks = 150;

/// How [queued] on Document [documentId] ended, checked every
/// [pageEditCheckIntervalProvider] for at most [pageEditMaxChecks] times
/// ([PageEditRunning] when it had not ended by then); null once [ref] is
/// gone. A failed check goes to [onCheckFailed] and is checked again.
Future<PageEditProgress?> checkPageTaskUntilDone(
  Ref ref,
  DocumentPagesRepository repository,
  int documentId,
  PageEditQueued queued, {
  required void Function(Object error) onCheckFailed,
}) async {
  final interval = ref.read(pageEditCheckIntervalProvider);
  PageEditProgress progress = const PageEditRunning();
  for (var check = 0; check < pageEditMaxChecks; check++) {
    await Future<void>.delayed(interval);
    if (!ref.mounted) return null;
    try {
      progress = await repository.checkProgress(documentId, queued);
    } catch (error) {
      // A failed check is not a failed edit: check again.
      onCheckFailed(error);
      continue;
    }
    if (progress is! PageEditRunning) break;
  }
  return ref.mounted ? progress : null;
}

/// Saves the edited pages of one Document, follows the Instance until the
/// Document holds them and undoes an edit (Paperless-AI). Kept while it
/// follows an edit, even after the editor and the Document closed, so the
/// outcome is told wherever the user is.
class DocumentPageEditController extends Notifier<PageEditPhase> {
  DocumentPageEditController(this.documentId);

  final int documentId;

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
    if (repository == null) {
      return PageEditSaveFailed(StateError('Not connected'));
    }
    if (state != PageEditPhase.idle) {
      return PageEditSaveFailed(StateError('Already saving'));
    }
    final keep = ref.keepAlive();
    state = PageEditPhase.saving;
    final PageEditResult result;
    try {
      result = await repository.editPages(
        documentId,
        pages,
        revision: revision,
      );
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
      case PageEditQueued():
        state = PageEditPhase.processing;
        unawaited(_follow(repository, result).whenComplete(keep.close));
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
    if (repository == null) {
      return PageSplitFailed(StateError('Not connected'));
    }
    if (state != PageEditPhase.idle) {
      return PageSplitFailed(StateError('Already saving'));
    }
    final keep = ref.keepAlive();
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
      // The original was left with the turned pages.
      await _showEdited(repository);
      _reloadEditor();
      if (ref.mounted) state = PageEditPhase.idle;
      keep.close();
      return PageSplitFailed(error.cause);
    } catch (error) {
      // Nothing changed on the Instance: the file on the device stays.
      if (ref.mounted) state = PageEditPhase.idle;
      keep.close();
      return PageSplitFailed(error);
    }
    switch (result) {
      case PageSplitStored(:final documents, :final originalChanged):
        _showSplit(deleteOriginal: deleteOriginal);
        if (originalChanged) await _showEdited(repository);
        if (ref.mounted) state = PageEditPhase.idle;
        keep.close();
        return PageSplitDone(documents);
      case PageSplitQueued(:final queued) when queued.taskId == null:
        // Nothing to follow: the new Documents appear once processed, and
        // a trashed original leaves the list now.
        _showSplit(deleteOriginal: deleteOriginal);
        state = PageEditPhase.idle;
        keep.close();
        return const PageSplitProcessing();
      case PageSplitQueued(:final queued):
        state = PageEditPhase.processing;
        unawaited(
          _followSplit(
            repository,
            queued,
            count: parts.length,
            deleteOriginal: deleteOriginal,
          ).whenComplete(keep.close),
        );
        return const PageSplitProcessing();
    }
  }

  /// Makes the version current again that was current before [stored].
  /// True when it did.
  Future<bool> undo(PageEditStored stored) async {
    final repository = ref.read(documentPagesRepositoryProvider);
    if (repository == null || state != PageEditPhase.idle) return false;
    final keep = ref.keepAlive();
    state = PageEditPhase.saving;
    try {
      await repository.undo(documentId, stored);
      await _showEdited(repository);
      _reloadEditor();
      return true;
    } catch (error) {
      _log('Failed to undo editing pages', error);
      return false;
    } finally {
      if (ref.mounted) state = PageEditPhase.idle;
      keep.close();
    }
  }

  /// Checks [queued] until the Instance is done with it, then shows the
  /// edited Document and tells the user how it went.
  Future<void> _follow(
    DocumentPagesRepository repository,
    PageEditQueued queued,
  ) async {
    final messenger = ref.read(appMessengerProvider);
    final progress = await _progressOf(repository, queued);
    if (progress == null) return;
    switch (progress) {
      case PageEditDone():
        await _showEdited(repository);
        _reloadEditor();
        messenger.show((l10n) => l10n.editPagesSaved);
      case PageEditFailed(:final message):
        _log('The Instance could not edit the pages', message);
        messenger.show(
          (l10n) => message == null
              ? l10n.editPagesProcessingFailed
              : l10n.editPagesProcessingFailedWithReason(message),
        );
      case PageEditRunning():
        // Shown as it is now; the edited pages follow once processed.
        await _showEdited(repository);
        _reloadEditor();
        messenger.show((l10n) => l10n.editPagesStillProcessing);
    }
    if (ref.mounted) state = PageEditPhase.idle;
  }

  /// Checks [queued] until the Instance is done with the split, then
  /// refreshes the views of Documents and tells how it went.
  Future<void> _followSplit(
    DocumentPagesRepository repository,
    PageEditQueued queued, {
    required int count,
    required bool deleteOriginal,
  }) async {
    final messenger = ref.read(appMessengerProvider);
    final progress = await _progressOf(repository, queued);
    if (progress == null) return;
    switch (progress) {
      case PageEditDone():
        _showSplit(deleteOriginal: deleteOriginal);
        messenger.show((l10n) => l10n.editPagesSplitDone(count));
      case PageEditFailed(:final message):
        _log('The Instance could not split the Document', message);
        messenger.show(
          (l10n) => message == null
              ? l10n.editPagesSplitFailed
              : l10n.editPagesSplitFailedWithReason(message),
        );
      case PageEditRunning():
        messenger.show((l10n) => l10n.editPagesSplitProcessing);
    }
    if (ref.mounted) state = PageEditPhase.idle;
  }

  /// The new Documents of a split show in the list; a trashed original
  /// leaves it.
  void _showSplit({required bool deleteOriginal}) {
    final invalidation = ref.read(documentInvalidationProvider);
    invalidation.documentsAdded();
    if (deleteOriginal) invalidation.documentsRemoved([documentId]);
  }

  Future<PageEditProgress?> _progressOf(
    DocumentPagesRepository repository,
    PageEditQueued queued,
  ) => checkPageTaskUntilDone(
    ref,
    repository,
    documentId,
    queued,
    onCheckFailed: (error) => _log('Failed to check edited pages', error),
  );

  /// An editor open on the Document (again) reads the file that changed.
  void _reloadEditor() {
    if (ref.mounted) ref.invalidate(editableDocumentFileProvider(documentId));
  }

  /// Reads the file again and refreshes every view of the Document, a
  /// pinned Document's offline copy included: replaced by the file just
  /// read, or dropped when it could not be read, so the old pages are not
  /// shown (or edited) again.
  Future<void> _showEdited(DocumentPagesRepository repository) async {
    final file = await repository.refreshFiles(documentId);
    if (!ref.mounted) return;
    ref.read(documentInvalidationProvider).documentFileChanged(documentId);
    final pinned = ref.read(pinnedDocumentProvider(documentId));
    if (pinned == null) return;
    final pins = ref.read(pinnedDocumentsProvider.notifier);
    if (file == null) {
      _log('Failed to read the edited file', null);
      await pins.dropOfflineCopy(documentId);
      return;
    }
    await pins.pin(
      documentId,
      title: pinned.title,
      correspondent: pinned.correspondent,
      fileBytes: file,
    );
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

/// The page editing of one Document, by id.
final documentPageEditProvider = NotifierProvider.autoDispose
    .family<DocumentPageEditController, PageEditPhase, int>(
      DocumentPageEditController.new,
    );
