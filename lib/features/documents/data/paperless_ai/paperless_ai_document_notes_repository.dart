import '../../../../core/instance/instance_client.dart';
import '../../../../core/instance/instance_error.dart';
import '../document_note.dart';
import '../document_notes_repository.dart';
import 'paperless_ai_documents_json.dart';

/// [DocumentNotesRepository] of a Paperless-AI Instance (Built-in Archive,
/// Paperless-AI 4.8.1+).
class PaperlessAiDocumentNotesRepository implements DocumentNotesRepository {
  const PaperlessAiDocumentNotesRepository(this._client);

  final InstanceClient _client;

  /// `GET /api/documents/<id>/notes`.
  @override
  Future<List<DocumentNote>> fetchNotes(int documentId) async =>
      parsePaperlessAiNotes(
        await _client.getJson('/api/documents/$documentId/notes'),
      );

  /// `POST /api/documents/<id>/notes`.
  @override
  Future<List<DocumentNote>> addNote(int documentId, String text) async {
    final json = await _client.postJson('/api/documents/$documentId/notes', {
      'text': text,
    });
    if (json is! List) throw const NotPaperlessAiError();
    return parsePaperlessAiNotes(json);
  }

  /// `DELETE /api/documents/<id>/notes/<noteId>`.
  @override
  Future<void> deleteNote(int documentId, int noteId) =>
      _client.delete('/api/documents/$documentId/notes/$noteId');
}
