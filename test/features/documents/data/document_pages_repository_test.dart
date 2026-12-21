import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/paperless_ngx_client.dart';
import 'package:paperless_ai/features/documents/data/document_binary_cache.dart';
import 'package:paperless_ai/features/documents/data/document_pages_repository.dart';
import 'package:paperless_ai/features/documents/data/paperless_ai/paperless_ai_document_pages_repository.dart';
import 'package:paperless_ai/features/documents/data/paperless_ngx/paperless_ngx_document_pages_repository.dart';

import '../../../support/fake_app_cache.dart';
import '../../../support/fake_instance.dart';
import '../../../support/fake_ngx_instance.dart';

void main() {
  late FakeAppCache cache;

  setUp(() => cache = FakeAppCache());

  group('Paperless-AI', () {
    late FakeInstance instance;

    DocumentPagesRepository repository() => PaperlessAiDocumentPagesRepository(
      client: InstanceClient(
        url: InstanceUrl.parse(FakeInstance.baseUrl),
        apiKey: FakeInstance.validKey,
        httpAdapter: instance,
      ),
      cache: cache,
    );

    setUp(() {
      instance = FakeInstance(version: '4.8.2')
        ..documents = const [FakeDocument(1, pageCount: 3)]
        ..currentVersions = {1: 2};
    });

    test('sends the pages in their new order, turned and removed', () async {
      final result = await repository().editPages(1, const [
        PageEdit(3),
        PageEdit(1, rotate: 90),
      ]);

      final request = instance.requests.last;
      expect(request.method, 'POST');
      expect(request.uri.path, '/api/documents/1/pages');
      // Page 2 is removed; a page not turned carries no rotate.
      expect(request.data, {
        'pages': [
          {'page': 3},
          {'page': 1, 'rotate': 90},
        ],
      });
      expect(result, isA<PageEditStored>());
      // The version current before, for Undo.
      expect((result as PageEditStored).previousVersion, 2);
      expect(instance.currentVersions[1], 3);
    });

    test('a full turn is no turn', () async {
      await repository().editPages(1, const [
        PageEdit(1, rotate: 360),
        PageEdit(2, rotate: 270),
      ]);

      expect(instance.pageEditRequests.single, {
        'pages': [
          {'page': 1},
          {'page': 2, 'rotate': 270},
        ],
      });
    });

    test('Undo makes the version before current again', () async {
      final result = await repository().editPages(1, const [PageEdit(2)]);
      await repository().undo(1, result as PageEditStored);

      expect(instance.activatedVersions, [(1, 2)]);
      expect(
        instance.requests.last.uri.path,
        '/api/documents/1/versions/2/activate',
      );
      expect(instance.currentVersions[1], 2);
    });

    test('an encrypted PDF is refused with its code', () async {
      instance.pageEditRefusal = (
        code: 'invalid_pdf',
        error: 'The PDF is encrypted',
      );

      await expectLater(
        repository().editPages(1, const [PageEdit(1, rotate: 90)]),
        throwsA(
          isA<BadRequestError>().having((e) => e.code, 'code', 'invalid_pdf'),
        ),
      );
    });

    test('splits by the pages of the current PDF, in one step', () async {
      final result = await repository().splitPages(1, const [
        [PageEdit(2), PageEdit(1)],
        [PageEdit(3)],
      ], deleteOriginal: true);

      expect(instance.pageEditRequests, isEmpty);
      final request = instance.requests.last;
      expect(request.uri.path, '/api/documents/1/split');
      expect(request.data, {
        'parts': [
          [2, 1],
          [3],
        ],
        'deleteOriginal': true,
      });
      expect((result as PageSplitStored).documents, [2, 3]);
    });

    test('a turned page is saved as a new version before splitting', () async {
      await repository().splitPages(1, const [
        [PageEdit(3, rotate: 90)],
        [PageEdit(1)],
      ], deleteOriginal: false);

      // Page 2 is left out; the new version holds pages 3 and 1.
      expect(instance.pageEditRequests.single, {
        'pages': [
          {'page': 3, 'rotate': 90},
          {'page': 1},
        ],
      });
      expect(instance.splitRequests.single, {
        'parts': [
          [1],
          [2],
        ],
        'deleteOriginal': false,
      });
    });

    test('reads the file and thumbnail again into the cache', () async {
      cache.entries[DocumentBinaryCache.fileKey(1)] = FakeInstance.avatarBytes;

      await repository().refreshFiles(1);

      expect(
        cache.entries[DocumentBinaryCache.fileKey(1)],
        FakeInstance.fileBytes(instance.documents.single),
      );
      expect(
        cache.entries[DocumentBinaryCache.thumbnailKey(1)],
        FakeInstance.thumbnailBytes(1),
      );
    });
  });

  group('Paperless-ngx', () {
    late FakeNgxInstance ngx;
    late PaperlessNgxClient client;

    DocumentPagesRepository repository() =>
        PaperlessNgxDocumentPagesRepository(client: client, cache: cache);

    void connect({required String version}) {
      ngx =
          FakeNgxInstance(
              version: version,
              apiVersions: version.startsWith('3.') ? {9, 10} : null,
            )
            ..documents = [
              FakeNgxDocument(id: 1, title: 'Scan', pageCount: 3, owner: 3),
            ];
      client = PaperlessNgxClient(
        url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
        token: FakeNgxInstance.validToken,
        httpAdapter: ngx,
      );
    }

    test('3.x: edit_pdf with update_document, followed by its task', () async {
      connect(version: '3.0.0');
      // The first answer tells the client the Instance speaks API v10.
      await client.getJson('/api/documents/1/');

      final result = await repository().editPages(1, const [
        PageEdit(2, rotate: 180),
        PageEdit(1),
      ]);

      final request = ngx.requests.last;
      expect(request.uri.path, '/api/documents/edit_pdf/');
      expect(request.data, {
        'documents': [1],
        'operations': [
          {'page': 2, 'rotate': 180},
          {'page': 1},
        ],
        'update_document': true,
      });
      expect(result, isA<PageEditQueued>());
      final queued = result as PageEditQueued;
      expect(queued.taskId, 'edit-1');

      expect(
        await repository().checkProgress(1, queued),
        isA<PageEditRunning>(),
      );

      ngx.finishTask('edit-1');
      expect(await repository().checkProgress(1, queued), isA<PageEditDone>());
    });

    test('3.x: a failed task is told', () async {
      connect(version: '3.0.0');
      await client.getJson('/api/documents/1/');
      final queued = await repository().editPages(1, const [
        PageEdit(1),
      ]) as PageEditQueued;

      ngx.finishTask('edit-1', status: 'FAILURE');

      expect(
        await repository().checkProgress(1, queued),
        isA<PageEditFailed>(),
      );
    });

    test('2.x: bulk_edit with method edit_pdf, then waits for the archived '
        'PDF', () async {
      connect(version: '2.18.0');

      final result = await repository().editPages(1, const [
        PageEdit(1, rotate: 90),
        PageEdit(3),
      ]);

      final request = ngx.requests.last;
      expect(request.uri.path, '/api/documents/bulk_edit/');
      expect(request.data, {
        'documents': [1],
        'method': 'edit_pdf',
        'parameters': {
          'operations': [
            {'page': 1, 'rotate': 90},
            {'page': 3},
          ],
          'update_document': true,
        },
      });
      final queued = result as PageEditQueued;
      expect(queued.taskId, isNull);
      expect(queued.archiveChecksum, 'archive-1');

      expect(
        await repository().checkProgress(1, queued),
        isA<PageEditRunning>(),
      );

      ngx.makeArchive(1);
      expect(await repository().checkProgress(1, queued), isA<PageEditDone>());
    });

    test('2.x: without an archived PDF the edit is done at once', () async {
      connect(version: '2.18.0');
      ngx.documents.single.hasArchive = false;

      final queued = await repository().editPages(1, const [
        PageEdit(2),
      ]) as PageEditQueued;

      expect(queued.archiveChecksum, isNull);
      expect(await repository().checkProgress(1, queued), isA<PageEditDone>());
    });

    test('3.x: splits with edit_pdf into new Documents', () async {
      connect(version: '3.0.0');
      await client.getJson('/api/documents/1/');

      final result = await repository().splitPages(1, const [
        [PageEdit(1)],
        [PageEdit(3, rotate: 270), PageEdit(2)],
      ], deleteOriginal: true);

      final request = ngx.requests.last;
      expect(request.uri.path, '/api/documents/edit_pdf/');
      expect(request.data, {
        'documents': [1],
        'operations': [
          {'page': 1, 'doc': 0},
          {'page': 3, 'rotate': 270, 'doc': 1},
          {'page': 2, 'doc': 1},
        ],
        'update_document': false,
        'delete_original': true,
        'include_metadata': true,
      });
      expect((result as PageSplitQueued).queued.taskId, 'edit-1');
    });

    test('2.x: splits with bulk_edit, without a task to follow', () async {
      connect(version: '2.18.0');

      final result = await repository().splitPages(1, const [
        [PageEdit(1)],
        [PageEdit(2)],
      ], deleteOriginal: false);

      final request = ngx.requests.last;
      expect(request.uri.path, '/api/documents/bulk_edit/');
      expect(request.data, {
        'documents': [1],
        'method': 'edit_pdf',
        'parameters': {
          'operations': [
            {'page': 1, 'doc': 0},
            {'page': 2, 'doc': 1},
          ],
          'update_document': false,
          'delete_original': false,
          'include_metadata': true,
        },
      });
      expect((result as PageSplitQueued).queued.taskId, isNull);
    });

    test('only the owner may edit the pages', () async {
      connect(version: '2.20.0');
      ngx.documents.single.owner = 99;

      await expectLater(
        repository().editPages(1, const [PageEdit(1, rotate: 90)]),
        throwsA(isA<ForbiddenError>()),
      );
    });

    test('has no Undo', () {
      connect(version: '3.0.0');

      expect(
        () => repository().undo(1, const PageEditStored(previousVersion: 1)),
        throwsUnsupportedError,
      );
    });
  });

  group('the task of an edit', () {
    test('reads v9 and v10 statuses and the failure text', () {
      expect(
        parsePaperlessNgxPageEditTask({'status': 'PENDING'}),
        isA<PageEditRunning>(),
      );
      expect(
        parsePaperlessNgxPageEditTask({'status': 'success'}),
        isA<PageEditDone>(),
      );
      expect(
        parsePaperlessNgxPageEditTask({
          'status': 'FAILURE',
          'result': 'Error performing PDF edit',
        }),
        isA<PageEditFailed>().having(
          (f) => f.message,
          'message',
          'Error performing PDF edit',
        ),
      );
      expect(
        parsePaperlessNgxPageEditTask({
          'status': 'failure',
          'result_message': 'Broken',
        }),
        isA<PageEditFailed>().having((f) => f.message, 'message', 'Broken'),
      );
      expect(parsePaperlessNgxPageEditTask(null), isA<PageEditRunning>());
    });
  });
}
