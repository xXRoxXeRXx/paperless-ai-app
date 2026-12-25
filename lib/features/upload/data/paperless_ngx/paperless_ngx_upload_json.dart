import '../upload_repository.dart';

// How the Paperless-ngx API writes the task that consumes an uploaded file.
// Only the Paperless-ngx repository uses this.

/// How a Paperless-ngx task ended; null while `PENDING` or `STARTED` (or
/// any status the app does not know). A `FAILURE` for a duplicate is
/// [ProcessingStatus.skipped], with the Document that already holds the
/// file when the task names it.
///
/// API v9 writes the status in capitals and the Document as
/// `related_document` (a string on 2.x, a number on 3.x); v10 writes the
/// status in lower case and the Documents as `related_document_ids`.
///
/// v9 names a duplicate only in its `result` text ("It is a duplicate of
/// Bill (#7)"). v10 has no result text: it names the existing Document in
/// `result_data.duplicate_of` (verified at paperless-ngx 3.6.0).
ProcessingUpdate? parsePaperlessNgxTask(Object? json) {
  if (json is! Map) return null;
  final result = json['result'] ?? json['result_message'];
  final status = json['status'];
  final related = json['related_document_ids'];
  final relatedId = _documentId(
    related is List && related.isNotEmpty
        ? related.first
        : json['related_document'],
  );
  final duplicateOf = switch (json['result_data']) {
    {'duplicate_of': final Object id} => _documentId(id),
    _ => null,
  };
  final duplicateText =
      result is String && result.toLowerCase().contains('duplicate');
  return switch (status is String ? status.toUpperCase() : null) {
    'SUCCESS' => ProcessingUpdate(
      ProcessingStatus.processed,
      documentId: relatedId,
    ),
    'FAILURE' when duplicateOf != null => ProcessingUpdate(
      ProcessingStatus.skipped,
      documentId: duplicateOf,
    ),
    'FAILURE' when duplicateText => ProcessingUpdate(
      ProcessingStatus.skipped,
      documentId: _documentId(_documentRef.firstMatch(result)?.group(1)),
    ),
    'FAILURE' || 'REVOKED' => const ProcessingUpdate(ProcessingStatus.failed),
    _ => null,
  };
}

/// The `#7` a v9 duplicate's result text names its Document by.
final _documentRef = RegExp(r'#(\d+)');

int? _documentId(Object? value) => switch (value) {
  final int id => id,
  final String id => int.tryParse(id.trim()),
  _ => null,
};
