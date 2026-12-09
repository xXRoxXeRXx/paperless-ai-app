import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/document_note.dart';
import '../data/document_notes_repository.dart';
import 'document_detail_controller.dart';

/// The notes of one Document, newest first (Built-in Archive, Paperless-AI
/// 4.8.1+). Adding and deleting update the list in place and refresh the
/// Document detail so `noteCount` stays in sync; failures throw the Instance's
/// error.
class DocumentNotesController extends AsyncNotifier<List<DocumentNote>> {
  DocumentNotesController(this.documentId);

  final int documentId;

  DocumentNotesRepository get _repository {
    final repository = ref.read(documentNotesRepositoryProvider);
    if (repository == null) throw StateError('Not connected');
    return repository;
  }

  @override
  Future<List<DocumentNote>> build() {
    final repository = ref.watch(documentNotesRepositoryProvider);
    if (repository == null) throw StateError('Not connected');
    return repository.fetchNotes(documentId);
  }

  /// Adds a note with [text] and updates the list from the Instance's answer.
  Future<void> add(String text) async {
    final notes = await _repository.addNote(documentId, text);
    if (!ref.mounted) return;
    state = AsyncData(notes);
    ref.invalidate(documentDetailProvider(documentId));
  }

  /// Deletes the note [noteId] and removes it from the list.
  Future<void> delete(int noteId) async {
    await _repository.deleteNote(documentId, noteId);
    if (!ref.mounted) return;
    state = AsyncData([
      for (final note in state.value ?? const <DocumentNote>[])
        if (note.id != noteId) note,
    ]);
    ref.invalidate(documentDetailProvider(documentId));
  }
}

/// The [DocumentNotesController] of one Document.
final documentNotesProvider = AsyncNotifierProvider.autoDispose
    .family<DocumentNotesController, List<DocumentNote>, int>(
      DocumentNotesController.new,
      retry: (_, _) => null,
    );
