import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import 'upload_file.dart';

/// One share arriving from another app: the files that could be read and how
/// many were missing or unreadable.
class SharedBatch {
  const SharedBatch({this.files = const [], this.skipped = 0});

  static const empty = SharedBatch();

  final List<UploadFile> files;
  final int skipped;

  bool get isEmpty => files.isEmpty && skipped == 0;
}

/// Files other apps send to this app through the system share menu
/// (device seam).
abstract interface class ShareIntake {
  /// The files shared while the app was not running, which started it.
  /// Empty when it was started some other way. Each share is handed out
  /// once.
  Future<SharedBatch> initialFiles();

  /// Files shared while the app runs, one batch per share.
  Stream<SharedBatch> get sharedFiles;
}

/// [ShareIntake] with the system share menu: Android share intents and the
/// iOS Share Extension. The plugin has already copied each shared file to
/// the app's cache.
class DeviceShareIntake implements ShareIntake {
  const DeviceShareIntake({
    this._getInitialMedia,
    this._getMediaStream,
    this._reset,
  });

  final Future<List<SharedMediaFile>> Function()? _getInitialMedia;
  final Stream<List<SharedMediaFile>> Function()? _getMediaStream;
  final Future<void> Function()? _reset;

  ReceiveSharingIntent get _plugin => ReceiveSharingIntent.instance;

  @override
  Future<SharedBatch> initialFiles() async {
    final shared = await (_getInitialMedia ?? _plugin.getInitialMedia)();
    // Marks the share as handled, so it does not come back on next start.
    unawaited((_reset ?? _plugin.reset)());
    return _toSharedBatch(shared);
  }

  @override
  Stream<SharedBatch> get sharedFiles =>
      (_getMediaStream ?? _plugin.getMediaStream)().asyncMap(_toSharedBatch);

  static Future<SharedBatch> _toSharedBatch(
    List<SharedMediaFile> shared,
  ) async {
    final files = <UploadFile>[];
    var skipped = 0;
    for (final file in shared) {
      if (!_isFile(file)) continue;
      try {
        files.add(
          await UploadFile.fromPath(file.path, mimeType: _mimeTypeOf(file)),
        );
      } on FileSystemException {
        skipped++;
      }
    }
    return SharedBatch(files: files, skipped: skipped);
  }

  /// Whether [file] is a file rather than a link or a text snippet. Android
  /// hands over a shared or opened text file (CSV, HTML) as text, with the
  /// path of its copy in place of the text.
  static bool _isFile(SharedMediaFile file) => switch (file.type) {
    SharedMediaType.image || SharedMediaType.file => true,
    SharedMediaType.text => _isCopiedFile(File(file.path)),
    _ => false,
  };

  static bool _isCopiedFile(File copy) => copy.isAbsolute && copy.existsSync();

  /// The type by the file's extension; else what the sending app said.
  static String? _mimeTypeOf(SharedMediaFile file) =>
      UploadFile.mimeTypeFor(file.path) ?? file.mimeType;
}

/// The app's [ShareIntake]. Override in tests with a fake.
final shareIntakeProvider = Provider<ShareIntake>(
  (ref) => const DeviceShareIntake(),
);
