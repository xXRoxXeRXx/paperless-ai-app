import '../../../core/capabilities/capabilities.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/upload/upload_library_store.dart';
import 'upload_repository.dart';

/// What an upload to a Library came to: the Instance's [result], and
/// whether the file went to the Instance's default Library in place of the
/// chosen one, because that is no longer available.
typedef LibraryUploadResult = ({UploadResult result, bool sentToDefault});

/// Uploads a file with [send] to the upload Library [library] that was
/// kept on its queue entry; [send] names the Library id to send, null for
/// the Instance's default Library.
///
/// Without a [library], or when the Instance has no Libraries (any
/// longer), no Library is sent. A [library] missing from the
/// [capabilities]' upload Libraries (deleted, or no write access) is left
/// out, and the file goes to the default Library ([sentToDefault]). When
/// the [capabilities] are not known yet, the [library] is sent.
///
/// When the Instance still refuses the Library (stale Capabilities):
/// Paperless-AI answers 403 when the user may not add to it, and rejects
/// the file when it is gone. The file is then sent once more without the
/// Library, with the same idempotency key, which the Instance takes again
/// after a refusal. A file that is rejected again was refused for itself,
/// not for its Library.
///
/// The app and the background run both send through here.
Future<LibraryUploadResult> uploadToLibrary(
  Future<UploadResult> Function(int? libraryId) send, {
  required UploadLibrary? library,
  required Capabilities? capabilities,
}) async {
  Future<LibraryUploadResult> toDefault({required bool fallback}) async {
    final result = await send(null);
    return (result: result, sentToDefault: fallback);
  }

  if (library == null) return toDefault(fallback: false);
  if (capabilities != null) {
    if (!capabilities.hasLibraries) return toDefault(fallback: false);
    if (!capabilities.uploadLibraries.any((l) => l.id == library.id)) {
      return toDefault(fallback: true);
    }
  }

  final UploadResult first;
  try {
    first = await send(library.id);
  } on ForbiddenError {
    return _retried(await send(null));
  }
  if (first is! UploadRejected) return (result: first, sentToDefault: false);
  return _retried(await send(null));
}

/// The answer to the retry without the Library: a rejection says the file
/// itself is refused, so it did not go to the default Library.
LibraryUploadResult _retried(UploadResult result) =>
    (result: result, sentToDefault: result is! UploadRejected);
