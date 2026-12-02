import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/documents/data/document_detail.dart';
import 'package:paperless_ai/features/documents/data/document_note.dart';

void main() {
  group('DocumentNote.tryParse', () {
    test('parses a full note payload with user, author and canDelete', () {
      final note = DocumentNote.tryParse({
        'id': 1,
        'text': 'Paid on 2 April by bank transfer',
        'createdAt': 1732800000000,
        'user': {'id': 2, 'username': 'alice', 'displayName': 'Alice'},
        'author': 'Alice',
        'canDelete': true,
      });

      expect(note, isNotNull);
      expect(note!.id, 1);
      expect(note.text, 'Paid on 2 April by bank transfer');
      expect(note.createdAt, DateTime.utc(2024, 11, 28, 13, 20));
      expect(note.author, 'Alice');
      expect(note.user, isNotNull);
      expect(note.user!.id, 2);
      expect(note.user!.username, 'alice');
      expect(note.user!.displayName, 'Alice');
      expect(note.canDelete, isTrue);
    });

    test(
      'falls back to user displayName or username when author is absent',
      () {
        final fromDisplayName = DocumentNote.tryParse({
          'id': 2,
          'text': 'Checked',
          'createdAt': 1732800000000,
          'user': {'id': 2, 'username': 'alice', 'displayName': 'Alice'},
        })!;
        expect(fromDisplayName.author, 'Alice');
        expect(fromDisplayName.canDelete, isFalse);

        final fromUsername = DocumentNote.tryParse({
          'id': 3,
          'text': 'Checked',
          'createdAt': 1732800000000,
          'user': {'id': 2, 'username': 'alice'},
        })!;
        expect(fromUsername.author, 'alice');
        expect(fromUsername.user!.displayName, isNull);
      },
    );

    test('handles missing user and author gracefully', () {
      final note = DocumentNote.tryParse({
        'id': 4,
        'text': 'Anonymous note',
        'createdAt': 1732800000000,
      })!;

      expect(note.user, isNull);
      expect(note.author, isNull);
      expect(note.canDelete, isFalse);
    });

    test('returns null when required fields are missing or malformed', () {
      expect(DocumentNote.tryParse(null), isNull);
      expect(DocumentNote.tryParse('not a map'), isNull);
      expect(
        DocumentNote.tryParse({'text': 'No id', 'createdAt': 1732800000000}),
        isNull,
      );
      expect(
        DocumentNote.tryParse({'id': 1, 'createdAt': 1732800000000}),
        isNull,
      );
      expect(DocumentNote.tryParse({'id': 1, 'text': 'No timestamp'}), isNull);
    });
  });

  group('DocumentDetail.noteCount', () {
    test('parses note_count when present and leaves null when absent', () {
      final withNotes = DocumentDetail.tryParse({
        'id': 42,
        'title': 'Invoice',
        'note_count': 3,
      })!;
      expect(withNotes.noteCount, 3);

      final zeroNotes = DocumentDetail.tryParse({
        'id': 42,
        'title': 'Invoice',
        'note_count': 0,
      })!;
      expect(zeroNotes.noteCount, 0);

      final withoutNotes = DocumentDetail.tryParse({
        'id': 42,
        'title': 'Invoice',
      })!;
      expect(withoutNotes.noteCount, isNull);

      final negativeNotes = DocumentDetail.tryParse({
        'id': 42,
        'title': 'Invoice',
        'note_count': -1,
      })!;
      expect(negativeNotes.noteCount, isNull);
    });
  });
}
