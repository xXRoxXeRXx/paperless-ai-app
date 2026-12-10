import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/connection_controller.dart';
import 'document_note.dart';
import 'paperless_ai/paperless_ai_document_notes_repository.dart';
import 'paperless_ngx/paperless_ngx_document_notes_repository.dart';

/// Reads, adds and deletes the notes on a Document. One implementation per
/// Instance Type.
abstract interface class DocumentNotesRepository {
  /// The notes on Document [documentId], newest first.
  Future<List<DocumentNote>> fetchNotes(int documentId);

  /// Adds a note with [text] to Document [documentId] and returns the
  /// updated list of notes.
  Future<List<DocumentNote>> addNote(int documentId, String text);

  /// Deletes one note from Document [documentId].
  Future<void> deleteNote(int documentId, int noteId);
}

/// The repository for the current connection; null while disconnected.
final documentNotesRepositoryProvider = Provider<DocumentNotesRepository?>((
  ref,
) {
  if (ref.watch(instanceClientProvider) case final client?) {
    return PaperlessAiDocumentNotesRepository(client);
  }
  if (ref.watch(paperlessNgxClientProvider) case final client?) {
    return PaperlessNgxDocumentNotesRepository(client);
  }
  return null;
});
