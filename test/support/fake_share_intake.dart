import 'dart:async';

import 'package:paperless_ai/core/upload/share_intake.dart';
import 'package:paperless_ai/core/upload/upload_file.dart';

/// Delivers files as if another app shared them through the system share
/// menu (device seam).
class FakeShareIntake implements ShareIntake {
  FakeShareIntake({List<UploadFile> initial = const []}) : _initial = initial;

  List<UploadFile> _initial;
  final _shares = StreamController<List<UploadFile>>.broadcast();

  /// Simulates a share while the app runs.
  void share(List<UploadFile> files) => _shares.add(files);

  @override
  Future<List<UploadFile>> initialFiles() async {
    final files = _initial;
    _initial = const [];
    return files;
  }

  @override
  Stream<List<UploadFile>> get sharedFiles => _shares.stream;
}
