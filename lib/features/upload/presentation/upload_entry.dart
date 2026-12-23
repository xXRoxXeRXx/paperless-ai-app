import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_messenger.dart';
import '../../../app/router.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/logging/log_redaction.dart';
import '../../../core/upload/document_picker.dart';
import 'upload_controller.dart';

/// The single entry seam for starting uploads from any source (file picker,
/// camera scan, or share menu) without leaving the current screen.
class UploadEntry {
  UploadEntry(this._ref);

  final Ref _ref;

  /// True while the system file picker or the photos are open.
  bool _picking = false;

  /// Opens the system file picker and immediately enqueues any selected files.
  /// Nothing happens while a picker is open already, such as after a second
  /// tap on the Widget's Upload file.
  Future<void> pickAndUpload() =>
      _pickAndUpload((picker) => picker.pick(), 'files');

  /// Opens the device's photos and immediately enqueues any selected ones.
  /// Nothing happens while a picker is open already.
  Future<void> pickPhotosAndUpload() =>
      _pickAndUpload((picker) => picker.pickPhotos(), 'photos');

  Future<void> _pickAndUpload(
    Future<List<UploadFile>> Function(DocumentPicker picker) pick,
    String what,
  ) async {
    if (_picking) return;
    _picking = true;
    final List<UploadFile> files;
    try {
      files = await pick(_ref.read(documentPickerProvider));
    } on Object catch (error) {
      // The system picker refused, for example because one is open in
      // another way: the user can try again.
      unawaited(
        _ref
            .read(appLoggerProvider)
            .warning(
              'upload',
              'Could not open the picker for $what',
              detail: describeErrorForLog(error),
            ),
      );
      return;
    } finally {
      _picking = false;
    }
    if (files.isEmpty) return;
    await enqueue(files);
  }

  /// Stages and enqueues [files] immediately, showing a brief Snackbar with a
  /// "View" action to open the Uploads screen unless it is already open.
  /// Completes once every file is staged or dropped, so [files] are no
  /// longer read. With [waitForCurrentMessage] the Snackbar shows after the
  /// current one instead of replacing it.
  Future<void> enqueue(
    List<UploadFile> files, {
    bool waitForCurrentMessage = false,
  }) async {
    if (files.isEmpty) return;
    final count = files.length;
    final staged = _ref.read(uploadControllerProvider.notifier).enqueue(files);
    final router = _ref.read(routerProvider);
    final onUploads = router.state.matchedLocation == AppRoutes.upload;
    _ref
        .read(appMessengerProvider)
        .show(
          (l10n) => l10n.uploadStartedMessage(count),
          actionLabel: onUploads ? null : (l10n) => l10n.uploadViewAction,
          onAction: onUploads ? null : openUploads,
          waitForCurrent: waitForCurrentMessage,
        );
    await staged;
  }

  /// Opens the Uploads status screen unless it is already shown.
  void openUploads() {
    final router = _ref.read(routerProvider);
    if (router.state.matchedLocation != AppRoutes.upload) {
      router.push(AppRoutes.upload);
    }
  }
}

/// The app's [UploadEntry]. Read it from a widget or provider:
/// `ref.read(uploadEntryProvider).pickAndUpload()` or `.enqueue(files)`.
final uploadEntryProvider = Provider<UploadEntry>(UploadEntry.new);
