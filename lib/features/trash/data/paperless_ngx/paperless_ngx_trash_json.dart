import '../../../documents/data/paperless_ngx/paperless_ngx_documents_json.dart';
import '../trashed_document.dart';

// How the Paperless-ngx API writes Documents in the trash. Only the
// Paperless-ngx repository uses this; the model knows nothing of the wire
// format.

/// One entry of `GET /api/trash/`: a full Document with `deleted_at`; null
/// without a Document id. It leaves the trash [trashDelayDays] after it
/// was deleted.
TrashedDocument? parsePaperlessNgxTrashedDocument(
  Object? json, {
  required int trashDelayDays,
}) {
  final document = parsePaperlessNgxDocumentRow(json);
  if (document == null) return null;
  final deleted = (json as Map)['deleted_at'];
  final deletedAt = deleted is String
      ? DateTime.tryParse(deleted)?.toLocal()
      : null;
  return TrashedDocument(
    document: document,
    deletedAt: deletedAt,
    purgeAt: deletedAt?.add(Duration(days: trashDelayDays)),
  );
}
