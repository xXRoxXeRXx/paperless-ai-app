import 'dart:async';

import 'package:paperless_ai/core/upload/share_intake.dart';
import 'package:paperless_ai/core/upload/upload_file.dart';

/// Delivers files as if another app shared them through the system share
/// menu (device seam).
class FakeShareIntake implements ShareIntake {
  FakeShareIntake({List<UploadFile> initial = const [], int initialSkipped = 0})
    : _initial = SharedBatch(files: initial, skipped: initialSkipped);

  SharedBatch _initial;
  final _shares = StreamController<SharedBatch>.broadcast();

  /// Simulates a share while the app runs.
  void share(List<UploadFile> files, {int skipped = 0}) =>
      _shares.add(SharedBatch(files: files, skipped: skipped));

  /// Simulates an error emitted by the share stream.
  void fail(Object error) => _shares.addError(error);

  @override
  Future<SharedBatch> initialFiles() async {
    final batch = _initial;
    _initial = SharedBatch.empty;
    return batch;
  }

  @override
  Stream<SharedBatch> get sharedFiles => _shares.stream;

  /// Files the app let go of, in order.
  final List<UploadFile> released = [];

  @override
  Future<void> release(List<UploadFile> files) async => released.addAll(files);
}
