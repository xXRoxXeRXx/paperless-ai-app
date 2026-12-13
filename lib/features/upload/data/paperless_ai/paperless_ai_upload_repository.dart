import '../../../../core/instance/instance_client.dart';
import '../../../../core/instance/instance_error.dart';
import '../../../documents/data/paperless_ai/paperless_ai_documents_json.dart';
import '../upload_repository.dart';

/// [UploadRepository] of a Paperless-AI Instance, through [InstanceClient].
class PaperlessAiUploadRepository implements UploadRepository {
  PaperlessAiUploadRepository({required this._client});

  final InstanceClient _client;

  /// `POST /api/documents/upload` with one [file] (multipart field `file`),
  /// sending [idempotencyKey] as `Idempotency-Key`. That key already keeps
  /// a retry after a lost answer from storing the file twice, so
  /// [afterLostAnswer] changes nothing.
  @override
  Future<UploadResult> upload(
    UploadFile file, {
    required String idempotencyKey,
    bool afterLostAnswer = false,
    InstanceCancelToken? cancelToken,
    void Function(double sent)? onProgress,
  }) async {
    final json = await _client.postMultipart(
      '/api/documents/upload',
      files: [('file', file)],
      headers: {'Idempotency-Key': idempotencyKey},
      cancelToken: cancelToken,
      onSendProgress: onProgress == null
          ? null
          : (sent, total) => onProgress(total <= 0 ? 0 : sent / total),
    );
    final results = json is Map ? json['results'] : null;
    final result = results is List && results.isNotEmpty
        ? parsePaperlessAiUploadResult(results.first)
        : null;
    if (result == null) throw const NotPaperlessAiError();
    return result;
  }

  /// `GET /api/documents/<id>` of a [DocumentTarget]. Paperless-AI names
  /// the stored Document, never a task: a [TaskTarget] is [NotFoundError].
  @override
  Future<ProcessingUpdate?> fetchProcessingUpdate(
    ProcessingTarget target,
  ) async {
    final documentId = switch (target) {
      DocumentTarget(:final documentId) => documentId,
      TaskTarget() => throw const NotFoundError(),
    };
    final json = await _client.getJson('/api/documents/$documentId');
    if (json is! Map || json['id'] is! int) throw const NotPaperlessAiError();
    final status = parsePaperlessAiProcessingStatus(json['status']);
    return status == null
        ? null
        : ProcessingUpdate(status, documentId: documentId);
  }
}

/// One entry of the upload answer's `results`; null when it is none of the
/// known results.
UploadResult? parsePaperlessAiUploadResult(Object? json) {
  if (json is! Map) return null;
  final id = switch (json['documentId'] ?? json['document_id']) {
    final int id => id,
    _ => null,
  };
  final message = switch (json['error'] ?? json['reason']) {
    final String m when m.isNotEmpty => m,
    _ => null,
  };
  return switch (json['status']) {
    'stored' when id != null => UploadStored(id),
    'duplicate' => UploadDuplicate(id),
    'rejected' => UploadRejected(message),
    'failed' => UploadFailed(message),
    'forwarded' => const UploadForwarded(),
    _ => null,
  };
}
