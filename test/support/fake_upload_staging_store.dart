import 'dart:async';
import 'dart:typed_data';

import 'package:paperless_ai/core/upload/upload_file.dart';
import 'package:paperless_ai/core/upload/upload_staging_store.dart';

/// In-memory [UploadStagingStore] for tests.
class FakeUploadStagingStore implements UploadStagingStore {
  final Map<String, Uint8List> files = {};
  var clears = 0;
  Object? failNextStage;

  /// When set, staging waits for it to complete, so a test can act while
  /// a file is being staged.
  Completer<void>? holdStaging;

  @override
  Future<StagedUploadFile> stage(String id, UploadFile file) async {
    await holdStaging?.future;
    final failure = failNextStage;
    if (failure != null) {
      failNextStage = null;
      throw failure;
    }
    final chunks = <int>[];
    await for (final chunk in file.openRead()) {
      chunks.addAll(chunk);
    }
    final bytes = Uint8List.fromList(chunks);
    final path = 'staged/$id';
    files[path] = bytes;
    return StagedUploadFile(
      path: path,
      name: file.name,
      mimeType: file.mimeType,
      length: bytes.length,
    );
  }

  @override
  UploadFile openStaged(StagedUploadFile staged) {
    final bytes = files[staged.path] ?? Uint8List(0);
    return UploadFile(
      name: staged.name,
      mimeType: staged.mimeType,
      length: bytes.length,
      openRead: () => Stream.value(bytes),
    );
  }

  @override
  Future<bool> exists(String path) async => files.containsKey(path);

  @override
  Future<void> delete(String path) async {
    files.remove(path);
  }

  @override
  Future<void> clear() async {
    clears++;
    files.clear();
  }
}
