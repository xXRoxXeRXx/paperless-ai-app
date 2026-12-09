import '../../../../core/instance/instance_error.dart';
import '../../../../core/instance/paperless_ngx_client.dart';
import '../upload_repository.dart';

/// [UploadRepository] of a Paperless-ngx Instance, through
/// [PaperlessNgxClient].
///
/// Paperless-ngx has no idempotent upload: `post_document` ignores an
/// `Idempotency-Key`, so none is sent. When the Instance took a file but
/// its answer was lost (a timeout), the upload queue's retry posts it
/// again; Paperless-ngx then runs a second task that fails as a duplicate
/// (a failed task in its web UI), and no second Document is created.
class PaperlessNgxUploadRepository implements UploadRepository {
  PaperlessNgxUploadRepository({required this._client});

  final PaperlessNgxClient _client;

  /// `POST /api/documents/post_document/` with one [file] (multipart field
  /// `document`). Paperless-ngx answers with the UUID of the task that
  /// consumes the file, which is [UploadForwarded]: there is no Processing
  /// Status to follow. A refused file (400, such as an unsupported type) is
  /// [UploadRejected] with the Instance's reason. [idempotencyKey] is not
  /// sent (see the class comment).
  @override
  Future<UploadResult> upload(
    UploadFile file, {
    required String idempotencyKey,
    InstanceCancelToken? cancelToken,
    void Function(double sent)? onProgress,
  }) async {
    final Object? json;
    try {
      json = await _client.postMultipart(
        '/api/documents/post_document/',
        files: [('document', file)],
        cancelToken: cancelToken,
        onSendProgress: onProgress == null
            ? null
            : (sent, total) => onProgress(total <= 0 ? 0 : sent / total),
      );
    } on BadRequestError catch (e) {
      if (e.statusCode != 400) rethrow;
      return UploadRejected(e.message);
    }
    if (json is! String || json.trim().isEmpty) {
      throw const NotPaperlessAiError();
    }
    return const UploadForwarded();
  }

  /// Not offered: Paperless-ngx returns no Document to follow (see
  /// `Capabilities.canTrackProcessing`).
  @override
  Future<ProcessingStatus?> fetchStatus(int documentId) =>
      throw UnsupportedError('Processing Status on Paperless-ngx');
}
