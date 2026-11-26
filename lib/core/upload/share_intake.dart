import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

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

/// [ShareIntake] with the system share menu: Android share intents and the
/// iOS Share Extension. The plugin has already copied each shared file to
/// the app's cache.
class DeviceShareIntake implements ShareIntake {
  const DeviceShareIntake();

  ReceiveSharingIntent get _plugin => ReceiveSharingIntent.instance;

  @override
  Future<List<UploadFile>> initialFiles() async {
    final shared = await _plugin.getInitialMedia();
    // Marks the share as handled, so it does not come back on next start.
    unawaited(_plugin.reset());
    return _toUploadFiles(shared);
  }

  @override
  Stream<List<UploadFile>> get sharedFiles =>
      _plugin.getMediaStream().asyncMap(_toUploadFiles);

  static Future<List<UploadFile>> _toUploadFiles(
    List<SharedMediaFile> shared,
  ) async => [
    for (final file in shared)
      if (file.type == SharedMediaType.image ||
          file.type == SharedMediaType.file)
        await UploadFile.fromPath(file.path, mimeType: _mimeTypeOf(file)),
  ];

  /// The type by the file's extension; else what the sending app said.
  static String? _mimeTypeOf(SharedMediaFile file) =>
      UploadFile.mimeTypeFor(file.path) ?? file.mimeType;
}

/// The app's [ShareIntake]. Override in tests with a fake.
final shareIntakeProvider = Provider<ShareIntake>(
  (ref) => const DeviceShareIntake(),
);
