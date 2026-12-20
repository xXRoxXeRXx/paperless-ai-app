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
  /// [afterLostAnswer] changes nothing. [tags] are sent by name, joined by
  /// commas (`tags`); the Instance creates a missing one. A comma in a name
  /// would split it into two tags, so it is sent as a space
  /// ([paperlessAiTagName]). [libraryId] goes as `libraryId` (Paperless-AI
  /// 4.8+), and is left out without one.
  @override
  Future<UploadResult> upload(
    UploadFile file, {
    required String idempotencyKey,
    bool afterLostAnswer = false,
    List<UploadTag> tags = const [],
    int? libraryId,
    InstanceCancelToken? cancelToken,
    void Function(double sent)? onProgress,
  }) async {
    final names = [
      for (final tag in tags)
        if (paperlessAiTagName(tag.name) case final name when name.isNotEmpty)
          name,
    ];
    final json = await _client.postMultipart(
      '/api/documents/upload',
      fields: {
        if (names.isNotEmpty) 'tags': [names.join(',')],
        if (libraryId != null) 'libraryId': ['$libraryId'],
      },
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

  /// Most checksums `POST /api/documents/lookup` takes at once.
  static const lookupBatch = 1000;

  /// `POST /api/documents/lookup` with `{"sha256": [...]}`, in batches of
  /// [lookupBatch]. It answers each checksum (lower case) with the id of a
  /// Document the key can read that has it, or null. In Companion Mode in
  /// front of Paperless-ngx 2.x, which keeps MD5 checksums only, it
  /// answers 409: nothing is known then.
  @override
  Future<Set<String>> filesHeld(List<FileChecksums> files) async {
    final wanted = {for (final f in files) f.sha256.toLowerCase()}.toList();
    final held = <String>{};
    for (var start = 0; start < wanted.length; start += lookupBatch) {
      final batch = wanted.sublist(
        start,
        (start + lookupBatch).clamp(0, wanted.length),
      );
      final Object? json;
      try {
        json = await _client.postJson('/api/documents/lookup', {
          'sha256': batch,
        }, quiet: true);
      } on ConflictError catch (e) {
        if (e.code != 'not_supported_by_backend') rethrow;
        return const {};
      }
      if (json is! Map) throw const NotPaperlessAiError();
      for (final hash in batch) {
        if (json[hash] is int) held.add(hash);
      }
    }
    return held;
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

/// [name] as a tag name Paperless-AI takes in its comma-joined `tags`
/// field: each comma becomes a space, and spaces in a row one.
String paperlessAiTagName(String name) =>
    name.replaceAll(',', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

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
