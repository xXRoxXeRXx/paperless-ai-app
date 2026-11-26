import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'upload_file.dart';

/// Files other apps send to this app through the system share menu
/// (device seam).
abstract interface class ShareIntake {
  /// The files shared while the app was not running, which started it.
  /// Empty when it was started some other way. Each share is handed out
  /// once.
  Future<List<UploadFile>> initialFiles();

  /// Files shared while the app runs, one list per share.
  Stream<List<UploadFile>> get sharedFiles;
}

/// The app's [ShareIntake]. Override in tests with a fake.
final shareIntakeProvider = Provider<ShareIntake>(
  (ref) => throw UnimplementedError(),
);
