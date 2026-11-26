import 'package:flutter/foundation.dart';

import '../../../core/upload/pending_upload_store.dart';

/// Reads the Documents still processing when the app last ended from the
/// [PendingUploadStore], and keeps the ones still processing now, writing
/// only when they changed.
class PendingUploadKeeper {
  PendingUploadKeeper(this._store);

  final PendingUploadStore _store;

  /// What the store holds, as last written or read.
  List<PendingUpload> _kept = const [];

  /// The Documents kept when the app last ended.
  Future<List<PendingUpload>> read() async => _kept = await _store.read();

  /// Keeps [pending] in place of what was kept, unless it is the same.
  Future<void> keep(List<PendingUpload> pending) async {
    if (listEquals(pending, _kept)) return;
    _kept = pending;
    await _store.write(pending);
  }
}
