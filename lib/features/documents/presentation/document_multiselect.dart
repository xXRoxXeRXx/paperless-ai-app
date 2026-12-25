import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import '../../../core/connection/account_work.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/instance_client.dart';
import '../../../core/share/share_service.dart';
import '../data/document_update.dart';
import '../data/documents_repository.dart';
import 'document_delete.dart';
import 'document_editor.dart';
import 'document_list_controller.dart';

/// Outcome of downloading the selected Documents as a ZIP archive.
sealed class ZipDownloadOutcome {
  const ZipDownloadOutcome();
}

/// The ZIP archive was downloaded and saved by the user.
final class ZipDownloadSaved extends ZipDownloadOutcome {
  const ZipDownloadSaved();
}

/// The user cancelled either the download or the system Save-as dialog.
final class ZipDownloadCancelled extends ZipDownloadOutcome {
  const ZipDownloadCancelled();
}

/// More Documents were selected than the Instance allows in one ZIP archive.
final class ZipDownloadTooMany extends ZipDownloadOutcome {
  const ZipDownloadTooMany(this.limit);

  final int limit;
}

/// The ZIP archive is too large to save on this device.
final class ZipDownloadTooLarge extends ZipDownloadOutcome {
  const ZipDownloadTooLarge();
}

/// Downloading or saving the ZIP archive failed.
final class ZipDownloadFailed extends ZipDownloadOutcome {
  const ZipDownloadFailed(this.error);

  final Object error;
}

/// State of multiselect mode in the Document list and grid.
class DocumentMultiselectState {
  const DocumentMultiselectState({
    this.selectedIds = const {},
    this.isDeleting = false,
    this.isDownloading = false,
    this.isEditing = false,
    this.downloadProgress,
  });

  final Set<int> selectedIds;
  final bool isDeleting;
  final bool isDownloading;

  /// A bulk metadata change is running.
  final bool isEditing;

  /// `0.0..1.0` when the Instance sent `Content-Length`, null while
  /// indeterminate.
  final double? downloadProgress;

  bool get isActive => selectedIds.isNotEmpty;
  bool get isBusy => isDeleting || isDownloading || isEditing;
  int get count => selectedIds.length;
  bool isSelected(int id) => selectedIds.contains(id);
}

/// Manages multiselect mode in the Document overview. Resets automatically
/// when the connection or query changes.
class DocumentMultiselectController extends Notifier<DocumentMultiselectState> {
  InstanceCancelToken? _downloadCancel;

  @override
  DocumentMultiselectState build() {
    ref.watch(connectedCredentialsProvider);
    ref.watch(documentQueryProvider);
    ref.onDispose(() {
      _downloadCancel?.cancel();
      _downloadCancel = null;
    });
    return const DocumentMultiselectState();
  }

  /// Starts multiselect mode with [id] selected.
  void start(int id) {
    if (state.isBusy) return;
    state = DocumentMultiselectState(selectedIds: {id});
  }

  /// Toggles [id] in the current selection. Exits multiselect automatically
  /// when the last selected Document is deselected.
  void toggle(int id) {
    if (state.isBusy) return;
    final next = Set<int>.of(state.selectedIds);
    if (!next.remove(id)) {
      next.add(id);
    }
    state = DocumentMultiselectState(selectedIds: next);
  }

  /// Selects all [ids] (for example every currently loaded selectable Document).
  void selectAll(Iterable<int> ids) {
    if (state.isBusy) return;
    state = DocumentMultiselectState(selectedIds: Set<int>.of(ids));
  }

  /// Clears the selection and exits multiselect mode.
  void clear() {
    if (state.isBusy) return;
    state = const DocumentMultiselectState();
  }

  /// Cancels an in-flight ZIP download, if any.
  void cancelDownload() {
    _downloadCancel?.cancel();
  }

  /// Cancels an in-flight ZIP download, or exits multiselect when idle.
  void dismissOrCancel() {
    if (state.isDownloading) {
      cancelDownload();
    } else if (!state.isBusy) {
      clear();
    }
  }

  /// Streams the selected Documents as a ZIP archive of their original files
  /// to a temporary file and hands it off through [ShareService.saveFile].
  ///
  /// Exits multiselect on save; keeps the selection on cancel or failure.
  /// Returns null when nothing is selected or another bulk action is running.
  Future<ZipDownloadOutcome?> downloadSelected({
    required String fallbackFileName,
  }) async {
    if (!state.isActive || state.isBusy) return null;
    final ids = state.selectedIds.toList();
    final repository = ref.read(documentsRepositoryProvider);
    if (repository == null) {
      return ZipDownloadFailed(StateError('Not connected'));
    }
    if (repository.maxZipDocuments case final limit? when ids.length > limit) {
      return ZipDownloadTooMany(limit);
    }
    final shareService = ref.read(shareServiceProvider);
    final cancel = InstanceCancelToken();
    _downloadCancel = cancel;
    state = DocumentMultiselectState(
      selectedIds: state.selectedIds,
      isDownloading: true,
    );

    File? tempFile;
    try {
      tempFile = await shareService.createTempFile(fallbackFileName);
      final downloaded = await repository.downloadZip(
        ids,
        target: tempFile,
        cancelToken: cancel,
        onProgress: (received, total) {
          if (!ref.mounted || !state.isDownloading || total <= 0) return;
          state = DocumentMultiselectState(
            selectedIds: state.selectedIds,
            isDownloading: true,
            downloadProgress: (received / total).clamp(0.0, 1.0),
          );
        },
      );
      final saved = await shareService.saveFile(
        downloaded.file,
        name: downloaded.fileName ?? fallbackFileName,
        mimeType: downloaded.contentType ?? 'application/zip',
      );
      tempFile = null;
      if (saved) {
        if (ref.mounted) state = const DocumentMultiselectState();
        return const ZipDownloadSaved();
      }
      return const ZipDownloadCancelled();
    } on InstanceRequestCancelled {
      return const ZipDownloadCancelled();
    } on SaveTooLargeError {
      return const ZipDownloadTooLarge();
    } catch (error) {
      return ZipDownloadFailed(error);
    } finally {
      if (identical(_downloadCancel, cancel)) _downloadCancel = null;
      if (ref.mounted && state.isDownloading) {
        state = DocumentMultiselectState(selectedIds: state.selectedIds);
      }
      if (tempFile != null) {
        try {
          if (await tempFile.exists()) await tempFile.delete();
        } catch (_) {}
      }
    }
  }

  /// Permanently deletes the selected Documents best-effort. Selection
  /// changes are ignored meanwhile; afterwards only the Documents that
  /// failed stay selected, so multiselect ends when all succeed. Null when
  /// nothing is selected, another bulk action is running, or the Account was
  /// switched meanwhile: the ids are other Documents there, and
  /// [DocumentDeleter] tells how far it got.
  Future<BatchDeleteResult?> deleteSelected() async {
    if (!state.isActive || state.isBusy) return null;
    final work = AccountWork.start(ref);
    final ids = state.selectedIds.toList();
    state = DocumentMultiselectState(
      selectedIds: state.selectedIds,
      isDeleting: true,
    );
    final result = await ref.read(documentDeleterProvider).deleteAll(ids);
    if (work.isCutOff) return null;
    if (ref.mounted) {
      state = DocumentMultiselectState(selectedIds: Set<int>.of(result.failed));
    }
    return result;
  }

  /// Applies [edit] to the selected Documents best-effort. Selection
  /// changes are ignored meanwhile; afterwards only the Documents that
  /// failed stay selected, so multiselect ends when all succeed. A failed
  /// request keeps the selection and is thrown. Null when nothing is
  /// selected, another bulk action is running, or the Account was switched
  /// meanwhile: the ids are other Documents there.
  Future<DocumentBulkEditResult?> editSelected(DocumentBulkEdit edit) async {
    if (!state.isActive || state.isBusy) return null;
    final work = AccountWork.start(ref);
    final selected = state.selectedIds;
    state = DocumentMultiselectState(selectedIds: selected, isEditing: true);
    try {
      final result = await ref
          .read(documentEditorProvider)
          .bulkEdit(selected.toList(), edit);
      if (work.isCutOff) return null;
      if (ref.mounted) {
        state = DocumentMultiselectState(
          selectedIds: Set<int>.of(result.failed),
        );
      }
      return result;
    } catch (_) {
      if (work.isCutOff) return null;
      if (ref.mounted) {
        state = DocumentMultiselectState(selectedIds: selected);
      }
      rethrow;
    }
  }
}

final documentMultiselectProvider =
    NotifierProvider.autoDispose<
      DocumentMultiselectController,
      DocumentMultiselectState
    >(DocumentMultiselectController.new);

/// Whether multiselect mode is currently active.
final documentMultiselectActiveProvider = Provider.autoDispose<bool>(
  (ref) => ref.watch(documentMultiselectProvider.select((s) => s.isActive)),
);

/// Whether Document [documentId] is currently checked in multiselect mode.
ProviderListenable<bool> documentIsMultiSelected(int documentId) =>
    documentMultiselectProvider.select((s) => s.isSelected(documentId));
