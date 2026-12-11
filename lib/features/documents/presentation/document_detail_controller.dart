import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_log.dart';
import '../../../core/logging/log_redaction.dart';
import '../../../core/print/print_service.dart';
import '../../../core/print/printable_pdf.dart';
import '../../../core/share/share_service.dart';
import '../data/document_detail.dart';
import '../data/document_file.dart';
import '../data/documents_repository.dart';
import 'document_delete.dart';
import 'document_selection.dart';

/// The metadata of one Document. Fails while disconnected.
final documentDetailProvider = FutureProvider.autoDispose
    .family<DocumentDetail, int>((ref, id) {
      final repository = ref.watch(documentsRepositoryProvider);
      if (repository == null) throw StateError('Not connected');
      return repository.fetchDocument(id);
    }, retry: (_, _) => null);

/// The file of one Document, from the cache when it was opened recently.
final documentFileProvider = FutureProvider.autoDispose
    .family<DocumentFile, int>((ref, id) {
      final repository = ref.watch(documentsRepositoryProvider);
      if (repository == null) throw StateError('Not connected');
      return repository.file(id);
    }, retry: (_, _) => null);

/// Result of saving a Document's file to the device.
enum DownloadOutcome { saved, cancelled, failed, unavailable }

/// Result of sharing a Document or opening it in another app.
enum HandOverOutcome { completed, noApp, failed, unavailable }

/// Result of printing a Document.
enum PrintOutcome { completed, cancelled, failed, unavailable }

/// Result of deleting a Document from the detail view.
typedef DocumentDetailDeleteResult = ({
  DocumentDeleteOutcome outcome,
  bool wasSelected,
});

/// Owns the in-flight action lock (`state == true` while busy) and
/// download, share, open-in-other-app, print and delete orchestration for
/// one Document.
class DocumentDetailController extends Notifier<bool> {
  DocumentDetailController(this.documentId);

  final int documentId;

  @override
  bool build() => false;

  SharedFile? _sharedFile(String fallbackName) {
    final file = ref.read(documentFileProvider(documentId)).value;
    if (file == null) return null;
    return sharedDocumentFile(
      file: file,
      fallbackName: fallbackName,
      detail: ref.read(documentDetailProvider(documentId)).value,
    );
  }

  Future<T> _runBusy<T>(Future<T> Function() action) async {
    state = true;
    try {
      return await action();
    } finally {
      if (ref.mounted) state = false;
    }
  }

  Future<T> _withSharedFile<T>({
    required String fallbackName,
    required T unavailable,
    required T failed,
    required Future<T> Function(ShareService service, SharedFile file) run,
  }) async {
    if (state) return unavailable;
    final shared = _sharedFile(fallbackName);
    if (shared == null) return unavailable;
    final service = ref.read(shareServiceProvider);
    return _runBusy(() async {
      try {
        return await run(service, shared);
      } catch (_) {
        return failed;
      }
    });
  }

  Future<DownloadOutcome> download({required String fallbackName}) =>
      _withSharedFile(
        fallbackName: fallbackName,
        unavailable: DownloadOutcome.unavailable,
        failed: DownloadOutcome.failed,
        run: (service, shared) async => await service.save(shared)
            ? DownloadOutcome.saved
            : DownloadOutcome.cancelled,
      );

  Future<HandOverOutcome> share({required String fallbackName}) =>
      _handOver(fallbackName: fallbackName, share: true);

  Future<HandOverOutcome> openInOtherApp({required String fallbackName}) =>
      _handOver(fallbackName: fallbackName, share: false);

  Future<HandOverOutcome> _handOver({
    required String fallbackName,
    required bool share,
  }) => _withSharedFile(
    fallbackName: fallbackName,
    unavailable: HandOverOutcome.unavailable,
    failed: HandOverOutcome.failed,
    run: (service, shared) async {
      if (share) {
        await service.share(shared);
        return HandOverOutcome.completed;
      }
      return await service.openInOtherApp(shared)
          ? HandOverOutcome.completed
          : HandOverOutcome.noApp;
    },
  );

  /// Sends the loaded file to the system print dialog as a job named after
  /// the Document's title, or [fallbackName] without one. An image whose
  /// header cannot be read fails before the dialog opens. The action lock
  /// is held only until the PDF for the dialog is built, not while the
  /// dialog stays open.
  Future<PrintOutcome> print({required String fallbackName}) async {
    if (state) return PrintOutcome.unavailable;
    final file = ref.read(documentFileProvider(documentId)).value;
    if (file == null || !PrintablePdf.supports(file.mimeType)) {
      return PrintOutcome.unavailable;
    }
    final title = ref.read(documentDetailProvider(documentId)).value?.title;
    final name = (title == null || title.trim().isEmpty)
        ? fallbackName
        : title.trim();
    final printable = PrintablePdf(bytes: file.bytes, mimeType: file.mimeType);
    final service = ref.read(printServiceProvider);
    final logger = ref.read(appLoggerProvider);

    PrintOutcome failed(Object error) {
      unawaited(
        logger.warning(
          'print',
          'Failed to print a ${file.mimeType} file',
          detail: describeErrorForLog(error),
        ),
      );
      return PrintOutcome.failed;
    }

    try {
      printable.validate();
    } catch (error) {
      return failed(error);
    }

    state = true;
    // Once released, the lock may belong to another action started since.
    var held = true;
    void release() {
      if (!held) return;
      held = false;
      if (ref.mounted) state = false;
    }

    try {
      final printed = await service.printPdf(
        name: name,
        layout: (format) async {
          try {
            return await printable.build(format);
          } finally {
            release();
          }
        },
      );
      return printed ? PrintOutcome.completed : PrintOutcome.cancelled;
    } catch (error) {
      return failed(error);
    } finally {
      release();
    }
  }

  Future<DocumentDetailDeleteResult?> delete() async {
    if (state) return null;
    final deleter = ref.read(documentDeleterProvider);
    final wasSelected = ref.read(documentSelectionProvider) == documentId;
    return _runBusy(() async {
      final outcome = await deleter.delete(documentId);
      return (outcome: outcome, wasSelected: wasSelected);
    });
  }
}

/// Action controller for one Document Detail screen; state is `true` while an
/// action (download, share, open, print or delete) is running.
final documentDetailControllerProvider = NotifierProvider.autoDispose
    .family<DocumentDetailController, bool, int>(DocumentDetailController.new);

/// [file] ready to hand to another app, named after the uploaded file
/// (or the title) with the extension of what the Instance served: the
/// archived PDF of a scanned image is shared as `.pdf`. Without a usable
/// name it gets [fallbackName], a translated name such as `Document-42`.
SharedFile sharedDocumentFile({
  required DocumentFile file,
  required String fallbackName,
  DocumentDetail? detail,
}) {
  final original = detail?.originalFileName;
  var base = original ?? detail?.title ?? '';
  String? originalExtension;
  final dot = base.lastIndexOf('.');
  if (original != null && dot > 0) {
    final candidate = base.substring(dot + 1);
    // The Instance controls this text: only a short alphanumeric extension
    // may reach the file name.
    if (RegExp(r'^[A-Za-z0-9]{1,10}$').hasMatch(candidate)) {
      originalExtension = candidate;
    }
    base = base.substring(0, dot);
  }
  base = base.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_').trim();
  if (base.isEmpty || RegExp(r'^\.+$').hasMatch(base)) base = fallbackName;
  final extension = file.extension ?? originalExtension;
  return SharedFile(
    bytes: file.bytes,
    name: extension == null ? base : '$base.$extension',
    mimeType: file.mimeType,
  );
}
