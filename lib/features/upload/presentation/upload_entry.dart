import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_messenger.dart';
import '../../../app/router.dart';
import '../../../core/upload/document_picker.dart';
import 'upload_controller.dart';

/// The single entry seam for starting uploads from any source (file picker,
/// camera scan, or share menu) without leaving the current screen.
class UploadEntry {
  UploadEntry(this._ref);

  final Ref _ref;

  /// Opens the system file picker and immediately enqueues any selected files.
  Future<void> pickAndUpload() async {
    final files = await _ref.read(documentPickerProvider).pick();
    if (files.isEmpty) return;
    await enqueue(files);
  }

  /// Opens the device's photos and immediately enqueues any selected ones.
  Future<void> pickPhotosAndUpload() async {
    final files = await _ref.read(documentPickerProvider).pickPhotos();
    if (files.isEmpty) return;
    await enqueue(files);
  }

  /// Stages and enqueues [files] immediately, showing a brief Snackbar with a
  /// "View" action to open the Uploads screen unless it is already open.
  /// Completes once every file is staged or dropped, so [files] are no
  /// longer read.
  Future<void> enqueue(List<UploadFile> files) async {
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
