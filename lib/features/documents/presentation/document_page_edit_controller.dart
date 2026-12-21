import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_messenger.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/logging/log_redaction.dart';
import '../data/document_pages_repository.dart';
import 'document_invalidation.dart';
import 'pinned_documents_controller.dart';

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

/// How long to wait between two checks of an edit the Instance processes.
final pageEditCheckIntervalProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 2),
);

/// After this many checks the app stops waiting for the Instance and shows
/// the Document as it is then (about five minutes at the usual interval).
const pageEditMaxChecks = 150;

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
  /// followed in the background ([PageEditPhase.processing]).
  Future<PageEditSaveOutcome> save(List<PageEdit> pages) async {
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
      result = await repository.editPages(documentId, pages);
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
    final interval = ref.read(pageEditCheckIntervalProvider);
    PageEditProgress progress = const PageEditRunning();
    for (var check = 0; check < pageEditMaxChecks; check++) {
      await Future<void>.delayed(interval);
      if (!ref.mounted) return;
      try {
        progress = await repository.checkProgress(documentId, queued);
      } catch (error) {
        // A failed check is not a failed edit: check again.
        _log('Failed to check edited pages', error);
        continue;
      }
      if (progress is! PageEditRunning) break;
    }
    if (!ref.mounted) return;
    switch (progress) {
      case PageEditDone():
        await _showEdited(repository);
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
        messenger.show((l10n) => l10n.editPagesStillProcessing);
    }
    if (ref.mounted) state = PageEditPhase.idle;
  }

  /// Reads the file again and refreshes every view of the Document, a
  /// pinned Document's offline copy included.
  Future<void> _showEdited(DocumentPagesRepository repository) async {
    await repository.refreshFiles(documentId);
    if (!ref.mounted) return;
    ref.read(documentInvalidationProvider).documentFileChanged(documentId);
    final pinned = ref.read(pinnedDocumentProvider(documentId));
    if (pinned != null) {
      // Takes the file just read into the cache.
      await ref
          .read(pinnedDocumentsProvider.notifier)
          .pin(
            documentId,
            title: pinned.title,
            correspondent: pinned.correspondent,
          );
    }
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
