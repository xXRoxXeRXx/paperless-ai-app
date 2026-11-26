import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router.dart';
import 'upload_controller.dart';

/// The one way into the upload form, for every source of files: the file
/// picker, the share menu and the camera scan.
class UploadEntry {
  UploadEntry(this._ref);

  final Ref _ref;

  /// Adds [files] to the upload form and shows it, unless it is shown
  /// already. With no [files] it just shows the form.
  void open([List<UploadFile> files = const []]) {
    _ref.read(uploadControllerProvider.notifier).addFiles(files);
    final router = _ref.read(routerProvider);
    if (router.state.matchedLocation != AppRoutes.upload) {
      router.push(AppRoutes.upload);
    }
  }
}

/// The app's [UploadEntry]. Read it from a widget or a provider:
/// `ref.read(uploadEntryProvider).open(files)`.
final uploadEntryProvider = Provider<UploadEntry>(UploadEntry.new);
