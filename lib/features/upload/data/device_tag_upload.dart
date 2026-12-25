import '../../../core/upload/account_data_guard.dart';
import '../../../core/upload/upload_queue_store.dart';
import '../../../core/upload/watched_folder_store.dart';
import 'upload_repository.dart';

/// Uploads [file] with [repository], tagged with the device tag of the
/// Watched Folder it came from ([origin]), when that folder has one
/// switched on. A file the user chose carries no tag. [libraryId] is
/// passed on to [UploadRepository.upload].
///
/// When the Paperless-ngx Instance no longer has the tag, the folder's tag
/// is marked missing, so the folder shows a hint and later uploads leave it
/// out, and the file is uploaded again without it. The tag is never
/// created again here: the user sets it up again in the folder's settings.
///
/// The app and the background run both send through here.
Future<UploadResult> uploadWithDeviceTag(
  UploadRepository repository,
  UploadFile file, {
  required UploadOrigin? origin,
  required WatchedFolderStore folders,
  required String idempotencyKey,
  bool afterLostAnswer = false,
  int? libraryId,
  InstanceCancelToken? cancelToken,
  void Function(double sent)? onProgress,
}) async {
  Future<UploadResult> send(List<UploadTag> tags) => repository.upload(
    file,
    idempotencyKey: idempotencyKey,
    afterLostAnswer: afterLostAnswer,
    tags: tags,
    libraryId: libraryId,
    cancelToken: cancelToken,
    onProgress: onProgress,
  );

  final folderId = origin?.folderId;
  final deviceTag = folderId == null
      ? null
      : (await folders.read()).byId(folderId)?.deviceTag;
  if (deviceTag == null || deviceTag.missing) return send(const []);
  try {
    return await send([UploadTag(name: deviceTag.name, id: deviceTag.id)]);
  } on UploadTagNotFoundError {
    try {
      await folders.update(
        (state) => state.updateFolder(
          folderId!,
          (f) => f.deviceTag == deviceTag
              ? f.copyWith(deviceTag: deviceTag.asMissing())
              : f,
        ),
      );
    } on AccountSignedOut {
      rethrow;
    } on Object {
      // Such as on full device storage: the next upload marks it. That
      // must not keep this file from being sent.
    }
    return send(const []);
  }
}
