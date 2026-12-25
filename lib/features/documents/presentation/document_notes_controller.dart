import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/account_work.dart';
import '../../../core/connection/connection_value.dart';
import '../data/document_note.dart';
import '../data/document_notes_repository.dart';
import 'document_detail_controller.dart';

/// The notes of one Document, newest first (Built-in Archive, Paperless-AI
/// 4.8.1+). Adding and deleting update the list in place and refresh the
/// Document detail so `noteCount` stays in sync; failures throw the Instance's
/// error. Once the user left the Account ([AccountWork]), the list stays as it
/// is and a failure is an [AccountChanged].
class DocumentNotesController extends AsyncNotifier<List<DocumentNote>> {
  DocumentNotesController(this.documentId);

  final int documentId;

  DocumentNotesRepository _repositoryOf(AccountWork work) {
    final repository = work.read(documentNotesRepositoryProvider);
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
    final work = AccountWork.start(ref);
    final repository = _repositoryOf(work);
    final notes = await work.send(() => repository.addNote(documentId, text));
    if (!ref.mounted || !work.isActive) return;
    state = AsyncData(notes);
    ref.invalidate(documentDetailProvider(documentId));
  }

  /// Deletes the note [noteId] and removes it from the list.
  Future<void> delete(int noteId) async {
    final work = AccountWork.start(ref);
    final repository = _repositoryOf(work);
    await work.send(() => repository.deleteNote(documentId, noteId));
    if (!ref.mounted || !work.isActive) return;
    if (state.currentValue case final notes?) {
      state = AsyncData([
        for (final note in notes)
          if (note.id != noteId) note,
      ]);
    } else {
      ref.invalidateSelf();
    }
    ref.invalidate(documentDetailProvider(documentId));
  }
}

/// The [DocumentNotesController] of one Document.
final documentNotesProvider = AsyncNotifierProvider.autoDispose
    .family<DocumentNotesController, List<DocumentNote>, int>(
      DocumentNotesController.new,
      retry: (_, _) => null,
    );
