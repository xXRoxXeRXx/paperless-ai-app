import '../../../../core/instance/instance_error.dart';
import '../../../../core/instance/paperless_ngx_client.dart';
import '../document_note.dart';
import '../document_notes_repository.dart';
import 'paperless_ngx_documents_json.dart';

/// [DocumentNotesRepository] of a Paperless-ngx Instance. Every call
/// answers with the Document's notes as they are afterwards.
///
/// Adding and deleting need the change permission on the Document; a
/// refusal throws [NoDocumentPermissionError].
class PaperlessNgxDocumentNotesRepository implements DocumentNotesRepository {
  const PaperlessNgxDocumentNotesRepository(this._client);

  final PaperlessNgxClient _client;

  static String _path(int documentId) => '/api/documents/$documentId/notes/';

  /// `GET /api/documents/<id>/notes/`.
  @override
  Future<List<DocumentNote>> fetchNotes(int documentId) async =>
      parsePaperlessNgxNotes(await _client.getJson(_path(documentId)));

  /// `POST /api/documents/<id>/notes/` with `{"note": text}`.
  @override
  Future<List<DocumentNote>> addNote(int documentId, String text) =>
      _changing(() => _client.postJson(_path(documentId), {'note': text}));

  /// `DELETE /api/documents/<id>/notes/?id=<noteId>`.
  @override
  Future<void> deleteNote(int documentId, int noteId) => _changing(
    () => _client.deleteJson(_path(documentId), query: {'id': '$noteId'}),
  );

  Future<List<DocumentNote>> _changing(Future<Object?> Function() send) async {
    try {
      return parsePaperlessNgxNotes(await send());
    } on ForbiddenError {
      throw const NoDocumentPermissionError();
    }
  }
}
