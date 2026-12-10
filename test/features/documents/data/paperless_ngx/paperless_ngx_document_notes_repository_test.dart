import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/paperless_ngx_client.dart';
import 'package:paperless_ai/features/documents/data/document_notes_repository.dart';
import 'package:paperless_ai/features/documents/data/paperless_ngx/paperless_ngx_document_notes_repository.dart';
import 'package:paperless_ai/features/documents/data/paperless_ngx/paperless_ngx_documents_json.dart';

import '../../../../support/fake_ngx_instance.dart';

void main() {
  late FakeNgxInstance ngx;

  DocumentNotesRepository repository() => PaperlessNgxDocumentNotesRepository(
    PaperlessNgxClient(
      url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
      token: FakeNgxInstance.validToken,
      httpAdapter: ngx,
    ),
  );

  setUp(() {
    ngx = FakeNgxInstance()
      ..documents = [
        FakeNgxDocument(
          id: 1,
          title: 'Power bill',
          notes: const [
            FakeNgxNote(
              id: 11,
              note: 'Paid',
              created: '2026-02-01T08:30:00.000000+01:00',
              firstName: 'Casey',
              lastName: 'Jones',
            ),
            FakeNgxNote(id: 10, note: 'Check amount', username: 'alex'),
          ],
        ),
        FakeNgxDocument(id: 2, title: 'Shared', userCanChange: false),
      ];
  });

  test('lists the notes with text, time and author', () async {
    final notes = await repository().fetchNotes(1);

    expect(ngx.requests.last.uri.path, '/api/documents/1/notes/');
    expect(notes.map((n) => n.id), [11, 10]);
    expect(notes.first.text, 'Paid');
    expect(notes.first.createdAt, DateTime.utc(2026, 2, 1, 7, 30));
    expect(notes.first.author, 'Casey Jones');
    expect(notes.first.user!.username, 'casey');
    // Without a name the username stands for the author.
    expect(notes.last.author, 'alex');
    expect(notes.every((n) => n.canDelete), isTrue);
  });

  test('adds a note and returns the updated list', () async {
    final notes = await repository().addNote(1, 'Filed');

    final request = ngx.requests.last;
    expect(request.method, 'POST');
    expect(request.data, {'note': 'Filed'});
    expect(notes.map((n) => n.text), ['Filed', 'Paid', 'Check amount']);
    expect(ngx.documents.first.notes, hasLength(3));
  });

  test('deletes a note by the id query parameter', () async {
    await repository().deleteNote(1, 11);

    final request = ngx.requests.last;
    expect(request.method, 'DELETE');
    expect(request.uri.path, '/api/documents/1/notes/');
    expect(request.uri.queryParameters, {'id': '11'});
    expect(ngx.documents.first.notes.map((n) => n.id), [10]);
  });

  test('an error in a 200 answer is thrown', () async {
    ngx.notesError = 'Note does not exist';

    await expectLater(
      repository().fetchNotes(1),
      throwsA(isA<BadRequestError>()),
    );
    await expectLater(
      repository().addNote(1, 'x'),
      throwsA(isA<BadRequestError>()),
    );
    await expectLater(
      repository().deleteNote(1, 11),
      throwsA(isA<BadRequestError>()),
    );
  });

  test('a Document the user may not change refuses changes', () async {
    await expectLater(
      repository().addNote(2, 'x'),
      throwsA(isA<NoDocumentPermissionError>()),
    );
    await expectLater(
      repository().deleteNote(2, 1),
      throwsA(isA<NoDocumentPermissionError>()),
    );
  });

  group('note count', () {
    test('comes from note_count, else from the notes list', () {
      Map<String, Object?> detail(Map<String, Object?> extra) => {
        'id': 1,
        'title': 'x',
        ...extra,
      };
      expect(
        parsePaperlessNgxDocumentDetail(detail({'note_count': 3}))!.noteCount,
        3,
      );
      expect(
        parsePaperlessNgxDocumentDetail(
          detail({
            'notes': [{}, {}],
          }),
        )!.noteCount,
        2,
      );
      expect(parsePaperlessNgxDocumentDetail(detail({}))!.noteCount, isNull);
    });
  });
}
