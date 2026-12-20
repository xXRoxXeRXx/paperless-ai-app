import '../../../core/capabilities/capabilities.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/upload/upload_library_store.dart';
import 'upload_repository.dart';

/// What an upload to a Library came to: the Instance's [result], whether
/// the file went to the Instance's default Library in place of the chosen
/// one, because that is no longer available ([sentToDefault]), and whether
/// the chosen Library took it ([sentToLibrary]).
typedef LibraryUploadResult = ({
  UploadResult result,
  bool sentToDefault,
  bool sentToLibrary,
});

/// Uploads a file with [send] to the upload Library [library] that was
/// kept on its queue entry; [send] names the Library id to send, null for
/// the Instance's default Library.
///
/// Without a [library], or when the Instance has no Libraries (any
/// longer), no Library is sent. A [library] missing from the
/// [capabilities]' upload Libraries (deleted, or no write access) is left
/// out. When the [capabilities] are not known yet, the [library] is sent.
///
/// When the Instance still refuses the Library (stale Capabilities), the
/// file is sent once more without it, with the same idempotency key,
/// which the Instance takes again after a refusal. Paperless-AI answers
/// 403 when the user may not add to the Library, and rejects the file
/// with "Library not found" when it is gone; a 404, or a 400 whose
/// message names the Library, counts too. Any other rejection is about the file itself: it
/// is not sent again.
///
/// [LibraryUploadResult.sentToDefault] holds only when the file was
/// stored or handed on without the chosen Library; a duplicate went
/// nowhere new. [LibraryUploadResult.sentToLibrary] holds only when the
/// file was sent with the chosen Library and the Instance stored it,
/// handed it on or already held it: the Library is still available.
///
/// The app and the background run both send through here.
Future<LibraryUploadResult> uploadToLibrary(
  Future<UploadResult> Function(int? libraryId) send, {
  required UploadLibrary? library,
  required Capabilities? capabilities,
}) async {
  Future<LibraryUploadResult> withoutLibrary({required bool fallback}) async {
    final result = await send(null);
    return (
      result: result,
      sentToDefault: fallback && _stored(result),
      sentToLibrary: false,
    );
  }

  if (library == null) return withoutLibrary(fallback: false);
  if (capabilities != null) {
    if (!capabilities.hasLibraries) return withoutLibrary(fallback: false);
    if (!capabilities.uploadLibraries.any((l) => l.id == library.id)) {
      return withoutLibrary(fallback: true);
    }
  }

  final UploadResult first;
  try {
    first = await send(library.id);
  } on InstanceError catch (error) {
    if (!_refusesLibrary(error)) rethrow;
    return withoutLibrary(fallback: true);
  }
  if (first case UploadRejected(:final reason) when _namesLibrary(reason)) {
    return withoutLibrary(fallback: true);
  }
  return (
    result: first,
    sentToDefault: false,
    sentToLibrary: _stored(first) || first is UploadDuplicate,
  );
}

/// The Instance stored the file, or handed it on.
bool _stored(UploadResult result) =>
    result is UploadStored || result is UploadForwarded;

/// Whether [error], the answer to an upload that named a Library, refuses
/// that Library: a 403, a 404, or a 400 whose message names it.
bool _refusesLibrary(InstanceError error) => switch (error) {
  ForbiddenError() => true,
  NotFoundError() => true,
  BadRequestError(:final message) => _namesLibrary(message),
  _ => false,
};

bool _namesLibrary(String? text) =>
    text != null && text.toLowerCase().contains('librar');
