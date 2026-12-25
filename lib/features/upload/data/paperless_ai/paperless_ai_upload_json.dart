import '../upload_repository.dart';

// How the Paperless-AI API writes the result of an upload. Only the
// Paperless-AI repository uses this.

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
