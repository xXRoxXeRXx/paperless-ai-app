import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/cache/app_cache.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/instance_connection.dart';
import '../../../core/instance/instance_error.dart';
import 'document_file.dart';
import 'paperless_ai/paperless_ai_document_pages_repository.dart';
import 'paperless_ngx/paperless_ngx_document_pages_repository.dart';

/// One page of a Document after editing its pages: [page] is its number in
/// the Document's current PDF (1 for the first), [rotate] how far it is
/// turned clockwise (0, 90, 180 or 270).
@immutable
class PageEdit {
  const PageEdit(this.page, {this.rotate = 0});

  final int page;
  final int rotate;

  @override
  bool operator ==(Object other) =>
      other is PageEdit && other.page == page && other.rotate == rotate;

  @override
  int get hashCode => Object.hash(page, rotate);

  @override
  String toString() => 'PageEdit($page, rotate: $rotate)';
}

/// The [file] of a Document as the Instance holds it now, for editing its
/// pages. [revision] tells it from the Document's other files; null when
/// the Instance did not tell.
typedef EditableDocumentFile = ({DocumentFile file, String? revision});

/// The Document holds another file than the one whose pages were edited:
/// their numbers would mean other pages, so nothing was sent, or the
/// Instance refused them because it has no such pages.
final class DocumentFileChangedError implements Exception {
  const DocumentFileChangedError();

  @override
  String toString() => 'DocumentFileChangedError';
}

/// The Instance refused to edit the PDF: it is encrypted or cannot be read.
final class InvalidPdfError implements Exception {
  const InvalidPdfError();

  @override
  String toString() => 'InvalidPdfError';
}

/// The Instance refused the edit because it would change nothing.
final class PagesUnchangedError implements Exception {
  const PagesUnchangedError();

  @override
  String toString() => 'PagesUnchangedError';
}

/// The Instance was asked to change something, but its answer never came
/// ([cause]: a timeout, a lost connection or a gateway that gave up
/// waiting). It may have done so, or still do so.
final class PageAnswerLost implements Exception {
  const PageAnswerLost(this.cause);

  final InstanceError cause;

  @override
  String toString() => 'PageAnswerLost($cause)';
}

/// How long to wait for the Instance to edit, split or merge PDFs, which
/// it does before it answers.
const pageRequestTimeout = Duration(minutes: 2);

/// Runs [send], a request that changes Documents: throws [PageAnswerLost]
/// when it failed in a way that does not tell whether they changed, and
/// [InvalidPdfError], [DocumentFileChangedError] or [PagesUnchangedError]
/// when the Instance refused it for that reason.
Future<T> sendPageRequest<T>(Future<T> Function() send) async {
  try {
    return await send();
  } on BadRequestError catch (error) {
    throw switch (error) {
      BadRequestError(code: 'invalid_pdf') => const InvalidPdfError(),
      BadRequestError(code: 'invalid_page' || 'no_pages') =>
        const DocumentFileChangedError(),
      BadRequestError(:final message?)
          when message.toLowerCase().contains('nothing to change') =>
        const PagesUnchangedError(),
      _ => error,
    };
  } on InstanceError catch (error) {
    final lost = switch (error) {
      TimeoutError(:final requestSent) ||
      UnreachableError(:final requestSent) => requestSent,
      // A reverse proxy lost the Instance or gave up waiting for it.
      // Cloudflare's: 520 (the Instance's answer broke off), 522 (it
      // stopped responding) and 524 (no answer in time). Its 521, 523, 525
      // and 526 mean that it never reached the Instance.
      InternalError(statusCode: 502 || 504 || 520 || 522 || 524) => true,
      _ => false,
    };
    if (lost) throw PageAnswerLost(error);
    rethrow;
  }
}

/// What saving edited pages started on the Instance.
sealed class PageEditResult {
  const PageEditResult();
}

/// The Instance stored the edited pages as a new version of the Document
/// (Paperless-AI). [previousVersion] is the version that was current
/// before, which Undo makes current again; null when the Instance did not
/// tell.
final class PageEditStored extends PageEditResult {
  const PageEditStored({this.previousVersion});

  final int? previousVersion;
}

/// The Instance processes the edited pages in its task queue
/// (Paperless-ngx); follow it with
/// [DocumentPagesRepository.checkProgress].
///
/// [taskId] names the task when the Instance answered with one (3.x).
/// Without one (2.x) the original file is already replaced and the
/// Instance makes its archived PDF again: the edit is done once the
/// archived PDF's checksum is no longer [archiveChecksum] (null: there
/// is no archived PDF to wait for).
final class PageEditQueued extends PageEditResult {
  const PageEditQueued({this.taskId, this.archiveChecksum});

  final String? taskId;
  final String? archiveChecksum;
}

/// How far the Instance got with a [PageEditQueued].
sealed class PageEditProgress {
  const PageEditProgress();
}

/// Still being processed.
final class PageEditRunning extends PageEditProgress {
  const PageEditRunning({this.listed = true});

  /// False when the Instance does not list the task: its queue has not
  /// taken it yet, or the task is gone for good.
  final bool listed;
}

/// The Document holds the edited pages.
final class PageEditDone extends PageEditProgress {
  const PageEditDone();
}

/// The Instance could not edit the pages; [message] is what its task said,
/// in English, when it said something.
final class PageEditFailed extends PageEditProgress {
  const PageEditFailed([this.message]);

  final String? message;
}

/// What splitting a Document started on the Instance.
sealed class PageSplitResult {
  const PageSplitResult();
}

/// The Instance stored the parts as new Documents [documents], in the
/// order of the parts (Paperless-AI).
final class PageSplitStored extends PageSplitResult {
  const PageSplitStored(this.documents, {this.originalChanged = false});

  final List<int> documents;

  /// Whether the original kept was left with the edited pages: turning
  /// them needed a new version, and making the one before current again
  /// failed.
  final bool originalChanged;
}

/// Splitting failed after the original had been given the edited pages,
/// and making its version before current again failed too, or giving it
/// the edited pages got no answer; [cause] is why the split failed.
final class PageSplitOriginalChanged implements Exception {
  const PageSplitOriginalChanged(this.cause, {this.splitSent = true});

  final Object cause;

  /// False when the Instance was never asked to split: giving the original
  /// the edited pages already got no answer.
  final bool splitSent;

  @override
  String toString() => 'PageSplitOriginalChanged($cause)';
}

/// The Instance makes the new Documents in its task queue
/// (Paperless-ngx). [queued] names the task to follow, when the Instance
/// answered with one; without it nothing can be followed.
final class PageSplitQueued extends PageSplitResult {
  const PageSplitQueued(this.queued);

  final PageEditQueued queued;
}

/// What merging Documents started on the Instance.
sealed class PageMergeResult {
  const PageMergeResult();
}

/// The Instance stored the merged Document [documentId] (Paperless-AI).
final class PageMergeStored extends PageMergeResult {
  const PageMergeStored(this.documentId);

  final int documentId;
}

/// The Instance merges in its task queue (Paperless-ngx). [queued] names
/// the task to follow, when the Instance answered with one.
final class PageMergeQueued extends PageMergeResult {
  const PageMergeQueued(this.queued);

  final PageEditQueued queued;
}

/// Turns, removes and reorders the pages of a Document. One implementation
/// per Instance Type; whether it is offered at all is for the
/// Capabilities (`canEditPages`) to say.
///
/// Whatever changes Documents throws [PageAnswerLost] when the Instance
/// did not answer; after any other error nothing changed, unless
/// [PageSplitOriginalChanged] says so.
abstract interface class DocumentPagesRepository {
  /// The file of Document [documentId], always read from the Instance
  /// (never from the cache or the offline copy) and then cached. Fails
  /// without a connection.
  Future<EditableDocumentFile> loadFile(int documentId);

  /// The revision of the file Document [documentId] holds now (see
  /// [EditableDocumentFile]); null when the Instance does not tell.
  Future<String?> readRevision(int documentId);

  /// Makes [pages], in their order, the pages of Document [documentId];
  /// pages of its current PDF left out are removed. At least one page.
  ///
  /// [revision] is that of the file the pages were numbered by
  /// ([loadFile]): throws [DocumentFileChangedError], changing nothing,
  /// when the Document holds another one by now. Null skips the check.
  Future<PageEditResult> editPages(
    int documentId,
    List<PageEdit> pages, {
    String? revision,
  });

  /// Makes each of [parts] (at least two, each with at least one page of
  /// the Document's current PDF, in its order and turned as given) a new
  /// Document with the metadata of Document [documentId]; pages in no
  /// part are left out. With [deleteOriginal] the Document then goes to
  /// the Trash. [revision] is checked as by [editPages].
  Future<PageSplitResult> splitPages(
    int documentId,
    List<List<PageEdit>> parts, {
    required bool deleteOriginal,
    String? revision,
  });

  /// Merges the Documents [ids] (at least two), in this order, into one new
  /// Document with the metadata of the first. [title] names it where the
  /// Instance takes one (Paperless-AI); null keeps the first one's. With
  /// [deleteOriginals] the Documents then go to the Trash.
  Future<PageMergeResult> mergeDocuments(
    List<int> ids, {
    String? title,
    required bool deleteOriginals,
  });

  /// How far the Instance got with [queued].
  Future<PageEditProgress> checkProgress(int documentId, PageEditQueued queued);

  /// Undoes [stored]: makes the version current again that was current
  /// before. Only where the Instance keeps versions (Paperless-AI).
  Future<void> undo(int documentId, PageEditStored stored);

  /// Drops the file and thumbnail of Document [documentId] kept on the
  /// device and reads them again from the Instance, so every view gets the
  /// edited pages. Returns the new file, or null when it could not be read
  /// (it is then read when next opened); a missing thumbnail does not
  /// count.
  Future<Uint8List?> refreshFiles(int documentId);
}

/// The repository for the current connection; null while disconnected.
final documentPagesRepositoryProvider = Provider<DocumentPagesRepository?>((
  ref,
) {
  final cache = ref.watch(appCacheProvider);
  return switch (ref.watch(instanceConnectionProvider)) {
    PaperlessAiConnection(:final client) => PaperlessAiDocumentPagesRepository(
      client: client,
      cache: cache,
    ),
    PaperlessNgxConnection(:final client) =>
      PaperlessNgxDocumentPagesRepository(client: client, cache: cache),
    null => null,
  };
});
