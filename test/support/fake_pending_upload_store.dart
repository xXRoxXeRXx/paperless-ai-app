import 'package:paperless_ai/core/upload/pending_upload_store.dart';

/// In-memory stand-in for the uploads kept across app starts (device
/// seam). App pumps that share it stand for a restart on one device.
class FakePendingUploadStore implements PendingUploadStore {
  /// What the app kept, as it wrote it.
  List<PendingUpload> uploads = [];

  @override
  Future<List<PendingUpload>> read() async => List.of(uploads);

  @override
  Future<void> write(List<PendingUpload> uploads) async =>
      this.uploads = List.of(uploads);
}
