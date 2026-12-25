import '../../../documents/data/paperless_ai/paperless_ai_documents_json.dart';
import '../trashed_document.dart';

// How the Paperless-AI API writes Documents in the trash. Only the
// Paperless-AI repository uses this; the model knows nothing of the wire
// format.

/// One row of `GET /api/trash`; null when it has no valid Document id.
TrashedDocument? parsePaperlessAiTrashedDocument(Object? json) {
  if (json is! Map) return null;
  final document = parsePaperlessAiDocumentRow(json);
  if (document == null) return null;
  final deletedBy = json['deletedBy'];
  return TrashedDocument(
    document: document,
    deletedAt: _parseTimestamp(json['deletedAt']),
    deletedBy: deletedBy is String && deletedBy.trim().isNotEmpty
        ? deletedBy.trim()
        : null,
    purgeAt: _parseTimestamp(json['purgeAt']),
  );
}

DateTime? _parseTimestamp(Object? value) {
  if (value is int) {
    return DateTime.fromMillisecondsSinceEpoch(value, isUtc: true).toLocal();
  }
  if (value is String && value.isNotEmpty) {
    return DateTime.tryParse(value)?.toLocal();
  }
  return null;
}
