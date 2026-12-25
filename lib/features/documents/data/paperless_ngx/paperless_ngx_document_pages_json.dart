import '../document_pages_repository.dart';

// How the Paperless-ngx API writes the task of a page edit. Only the
// Paperless-ngx repository uses this.

/// How the Paperless-ngx task of an edit stands: `SUCCESS` is done,
/// `FAILURE` and `REVOKED` failed (with the task's `result` in API v9, or
/// `result_message` in v10), anything else is still running. v10 writes
/// the status in lower case.
PageEditProgress parsePaperlessNgxPageEditTask(Object? json) {
  if (json is! Map) return const PageEditRunning();
  final status = json['status'];
  final message = switch (json['result'] ?? json['result_message']) {
    final String text when text.trim().isNotEmpty => text.trim(),
    _ => null,
  };
  return switch (status is String ? status.toUpperCase() : null) {
    'SUCCESS' => const PageEditDone(),
    'FAILURE' || 'REVOKED' => PageEditFailed(message),
    _ => const PageEditRunning(),
  };
}
