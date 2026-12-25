import 'dart:io';
import 'dart:typed_data';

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

/// A cache on a full device: nothing can be written or removed.
class _FullAppCache extends FakeAppCache {
  @override
  Future<void> write(String key, Uint8List bytes) =>
      throw const FileSystemException('No space left on device');

  @override
  Future<void> remove(String key) =>
      throw const FileSystemException('Cannot delete');
}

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

    test('a 403 stays a general refusal', () async {
      instance.failRequest = (request) => request.method == 'GET' ? null : 403;

      await expectLater(
        repository().editPages(1, const [PageEdit(1, rotate: 90)]),
        throwsA(isA<ForbiddenError>()),
      );
      await expectLater(
        repository().splitPages(1, const [
          [PageEdit(1)],
          [PageEdit(2)],
        ], deleteOriginal: true),
        throwsA(isA<ForbiddenError>()),
      );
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

    for (final (code, error, matcher) in [
      ('invalid_pdf', 'The PDF is encrypted', isA<InvalidPdfError>()),
      ('invalid_page', 'No such page', isA<DocumentFileChangedError>()),
      ('no_pages', 'No pages', isA<DocumentFileChangedError>()),
      ('other', 'Nothing to change', isA<PagesUnchangedError>()),
      ('other', 'Something else', isA<BadRequestError>()),
    ]) {
      test('the refusal $code "$error" is told by its type', () async {
        instance.pageEditRefusal = (code: code, error: error);

        await expectLater(
          repository().editPages(1, const [PageEdit(1, rotate: 90)]),
          throwsA(matcher),
        );
        // Splitting saves turned pages first.
        await expectLater(
          repository().splitPages(1, const [
            [PageEdit(1, rotate: 90)],
            [PageEdit(2)],
          ], deleteOriginal: false),
          throwsA(matcher),
        );
      });
    }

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
      final result = await repository().splitPages(1, const [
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
      // The original gets its pages back.
      expect(instance.activatedVersions, [(1, 2)]);
      expect(instance.currentVersions[1], 2);
      expect((result as PageSplitStored).originalChanged, isFalse);
    });

    test('a trashed original is not given its pages back', () async {
      await repository().splitPages(1, const [
        [PageEdit(1, rotate: 90)],
        [PageEdit(2)],
      ], deleteOriginal: true);

      expect(instance.splitRequests, hasLength(1));
      expect(instance.activatedVersions, isEmpty);
    });

    test('a failed split gives the original its pages back', () async {
      instance.failRequest = (request) =>
          request.path.endsWith('/split') ? 500 : null;

      await expectLater(
        repository().splitPages(1, const [
          [PageEdit(1, rotate: 90)],
          [PageEdit(2)],
        ], deleteOriginal: false),
        throwsA(isA<InstanceError>()),
      );
      expect(instance.activatedVersions, [(1, 2)]);
    });

    test('a split that leaves the original changed says so', () async {
      instance.failRequest = (request) =>
          request.path.endsWith('/split') || request.path.endsWith('/activate')
          ? 500
          : null;

      await expectLater(
        repository().splitPages(1, const [
          [PageEdit(1, rotate: 90)],
          [PageEdit(2)],
        ], deleteOriginal: false),
        throwsA(
          isA<PageSplitOriginalChanged>().having(
            (e) => e.cause,
            'cause',
            isA<InstanceError>(),
          ),
        ),
      );
    });

    test('splitting without turns leaves the versions alone', () async {
      instance.failRequest = (request) =>
          request.path.endsWith('/split') ? 500 : null;

      await expectLater(
        repository().splitPages(1, const [
          [PageEdit(1)],
          [PageEdit(2)],
        ], deleteOriginal: false),
        throwsA(isA<InstanceError>()),
      );
      expect(instance.pageEditRequests, isEmpty);
      expect(instance.activatedVersions, isEmpty);
    });

    test('merges in the chosen order, with a title', () async {
      instance.documents = const [
        FakeDocument(1, title: 'Letter', pageCount: 2),
        FakeDocument(2, title: 'Appendix', pageCount: 1),
        FakeDocument(3, title: 'Cover', pageCount: 1),
      ];

      final result = await repository().mergeDocuments(
        [3, 1, 2],
        title: '  Contract  ',
        deleteOriginals: false,
      );

      final request = instance.requests.last;
      expect(request.method, 'POST');
      expect(request.uri.path, '/api/documents/merge');
      expect(request.data, {
        'ids': [3, 1, 2],
        'title': 'Contract',
        'deleteOriginals': false,
      });
      expect((result as PageMergeStored).documentId, 4);
      expect(instance.documents.first.title, 'Contract');
      expect(instance.documents, hasLength(4));
    });

    test('merging without a title keeps the first one\'s', () async {
      instance.documents = const [FakeDocument(1), FakeDocument(2)];

      await repository().mergeDocuments(
        [2, 1],
        title: ' ',
        deleteOriginals: true,
      );

      expect(instance.mergeRequests.single, {
        'ids': [2, 1],
        'deleteOriginals': true,
      });
      expect(instance.documents.single.title, 'Document 2');
    });

    test('Documents of different Libraries are refused', () async {
      instance.documents = const [
        FakeDocument(1, libraryId: 1),
        FakeDocument(2, libraryId: 3),
      ];

      await expectLater(
        repository().mergeDocuments([1, 2], deleteOriginals: false),
        throwsA(isA<BadRequestError>()),
      );
    });

    test('changes to Documents wait longer for the answer', () async {
      instance.documents = const [FakeDocument(1), FakeDocument(2)];
      final edited = await repository().editPages(1, const [PageEdit(1)]);
      await repository().undo(1, edited as PageEditStored);
      await repository().splitPages(1, const [
        [PageEdit(1)],
        [PageEdit(2)],
      ], deleteOriginal: false);
      await repository().mergeDocuments([1, 2], deleteOriginals: false);

      final posts = instance.requests.where((r) => r.method == 'POST');
      expect(posts, hasLength(4));
      for (final request in posts) {
        expect(request.receiveTimeout, pageRequestTimeout);
      }
    });

    for (final lost in FakeLostAnswer.values) {
      test('an answer lost by ${lost.name} leaves the result open', () async {
        instance
          ..documents = const [FakeDocument(1), FakeDocument(2)]
          ..loseAnswer = (request) => request.method == 'POST' ? lost : null;

        final open = throwsA(isA<PageAnswerLost>());
        await expectLater(
          repository().mergeDocuments([1, 2], deleteOriginals: false),
          open,
        );
        await expectLater(
          repository().splitPages(1, const [
            [PageEdit(1)],
            [PageEdit(2)],
          ], deleteOriginal: false),
          open,
        );
        await expectLater(repository().editPages(1, const [PageEdit(1)]), open);
        await expectLater(
          repository().undo(1, const PageEditStored(previousVersion: 2)),
          open,
        );
      });
    }

    test('a gateway that gave up waiting leaves the result open', () async {
      for (final status in [502, 504, 520, 522, 524]) {
        instance.failRequest = (_) => status;
        await expectLater(
          repository().mergeDocuments([1, 2], deleteOriginals: false),
          throwsA(isA<PageAnswerLost>()),
        );
      }
    });

    test('without a connection nothing was sent', () async {
      for (final (failure, error) in [
        (FakeNetworkFailure.unreachable, isA<UnreachableError>()),
        (FakeNetworkFailure.timeout, isA<TimeoutError>()),
      ]) {
        instance.networkFailure = failure;
        await expectLater(
          repository().mergeDocuments([1, 2], deleteOriginals: false),
          throwsA(error),
        );
      }
    });

    test('no answer before the change is sent is a plain failure', () async {
      instance.loseAnswer = (request) =>
          request.method == 'GET' ? FakeLostAnswer.timeout : null;

      await expectLater(
        repository().editPages(1, const [PageEdit(1)]),
        throwsA(isA<TimeoutError>()),
      );
      expect(instance.pageEditRequests, isEmpty);
    });

    test('no answer to turning pages before a split may leave the original '
        'changed', () async {
      instance.loseAnswer = (request) =>
          request.path.endsWith('/pages') ? FakeLostAnswer.timeout : null;

      await expectLater(
        repository().splitPages(1, const [
          [PageEdit(1, rotate: 90)],
          [PageEdit(2)],
        ], deleteOriginal: false),
        throwsA(
          isA<PageSplitOriginalChanged>().having(
            (e) => e.cause,
            'cause',
            isA<PageAnswerLost>(),
          ),
        ),
      );
      expect(instance.splitRequests, isEmpty);
    });

    test('loads the file from the Instance, not from the cache', () async {
      cache.entries[DocumentBinaryCache.fileKey(1)] = FakeInstance.avatarBytes;
      cache.entries[DocumentBinaryCache.thumbnailKey(1)] =
          FakeInstance.avatarBytes;

      final loaded = await repository().loadFile(1);

      final current = FakeInstance.fileBytes(instance.documents.single);
      expect(loaded.file.bytes, current);
      expect(loaded.revision, '2');
      expect(cache.entries[DocumentBinaryCache.fileKey(1)], current);
      // The thumbnail of the old file goes with it.
      expect(cache.entries[DocumentBinaryCache.thumbnailKey(1)], isNull);
    });

    test('loads the file although it cannot be cached', () async {
      final current = FakeInstance.fileBytes(instance.documents.single);
      cache = _FullAppCache();
      expect((await repository().loadFile(1)).file.bytes, current);

      cache.entries[DocumentBinaryCache.fileKey(1)] = FakeInstance.avatarBytes;
      expect((await repository().loadFile(1)).file.bytes, current);
    });

    test('a file that cannot be loaded leaves the cached one', () async {
      cache.entries[DocumentBinaryCache.fileKey(1)] = FakeInstance.avatarBytes;
      instance.networkFailure = FakeNetworkFailure.unreachable;

      await expectLater(
        repository().loadFile(1),
        throwsA(isA<UnreachableError>()),
      );
      expect(
        cache.entries[DocumentBinaryCache.fileKey(1)],
        FakeInstance.avatarBytes,
      );
    });

    test('edits and splits nothing once the Document changed', () async {
      final revision = (await repository().loadFile(1)).revision;
      instance.currentVersions[1] = 3;

      final changed = throwsA(isA<DocumentFileChangedError>());
      await expectLater(
        repository().editPages(1, const [PageEdit(1)], revision: revision),
        changed,
      );
      for (final rotate in [0, 90]) {
        await expectLater(
          repository().splitPages(
            1,
            [
              [PageEdit(1, rotate: rotate)],
              const [PageEdit(2)],
            ],
            deleteOriginal: false,
            revision: revision,
          ),
          changed,
        );
      }
      expect(instance.pageEditRequests, isEmpty);
      expect(instance.splitRequests, isEmpty);
    });

    test('reads the file and thumbnail again into the cache', () async {
      cache.entries[DocumentBinaryCache.fileKey(1)] = FakeInstance.avatarBytes;

      final file = await repository().refreshFiles(1);

      expect(file, FakeInstance.fileBytes(instance.documents.single));

      expect(
        cache.entries[DocumentBinaryCache.fileKey(1)],
        FakeInstance.fileBytes(instance.documents.single),
      );
      expect(
        cache.entries[DocumentBinaryCache.thumbnailKey(1)],
        FakeInstance.thumbnailBytes(1),
      );
    });

    test('a file that cannot be read again is not returned', () async {
      cache.entries[DocumentBinaryCache.fileKey(1)] = FakeInstance.avatarBytes;
      instance.failRequest = (request) =>
          request.path.endsWith('/file') ? 500 : null;

      expect(await repository().refreshFiles(1), isNull);
      // The old file is gone, to be read when next opened.
      expect(cache.entries[DocumentBinaryCache.fileKey(1)], isNull);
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

    for (final version in ['2.20.0', '3.0.0']) {
      test('$version: loads the current file and edits and splits nothing once '
          'the Document changed', () async {
        connect(version: version);
        await client.getJson('/api/documents/1/');
        cache.entries[DocumentBinaryCache.fileKey(1)] = Uint8List(1);

        final loaded = await repository().loadFile(1);
        expect(loaded.file.bytes, FakeNgxInstance.fileBytes(1));
        expect(loaded.revision, isNotNull);

        Future<void> edit() => repository().editPages(1, const [
          PageEdit(1),
        ], revision: loaded.revision);
        Future<void> split() => repository().splitPages(
          1,
          const [
            [PageEdit(1)],
            [PageEdit(2)],
          ],
          deleteOriginal: false,
          revision: loaded.revision,
        );

        ngx.documents.single.checksum = 'replaced';
        final changed = throwsA(isA<DocumentFileChangedError>());
        await expectLater(edit(), changed);
        await expectLater(split(), changed);
        expect(ngx.pdfEdits, isEmpty);

        ngx.documents.single.checksum = null;
        await edit();
        expect(ngx.pdfEdits, hasLength(1));
      });
    }

    test('loads the file although it cannot be cached', () async {
      connect(version: '3.0.0');
      cache = _FullAppCache();

      final loaded = await repository().loadFile(1);

      expect(loaded.file.bytes, FakeNgxInstance.fileBytes(1));
    });

    test('reads the file and thumbnail again into the cache', () async {
      cache.entries[DocumentBinaryCache.fileKey(1)] = FakeInstance.avatarBytes;
      cache.entries[DocumentBinaryCache.thumbnailKey(1)] =
          FakeInstance.avatarBytes;

      final file = await repository().refreshFiles(1);

      expect(file, FakeNgxInstance.fileBytes(1));
      expect(cache.entries, {
        DocumentBinaryCache.fileKey(1): FakeNgxInstance.fileBytes(1),
        DocumentBinaryCache.thumbnailKey(1): FakeNgxInstance.thumbnailBytes(1),
      });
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

    test('2.x: an edit is done once there is no archived PDF any more, but '
        'not when the Instance tells no checksum', () async {
      connect(version: '2.18.0');
      final queued = await repository().editPages(1, const [
        PageEdit(2),
      ]) as PageEditQueued;
      expect(queued.archiveChecksum, 'archive-1');

      ngx.documents.single.hasArchive = false;
      expect(await repository().checkProgress(1, queued), isA<PageEditDone>());

      ngx.withoutChecksums = true;
      expect(
        await repository().checkProgress(1, queued),
        isA<PageEditRunning>(),
      );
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

    for (final version in ['3.0.0', '2.20.0']) {
      test('$version: only the owner may edit or split the pages, and a '
          'refusal is announced', () async {
        connect(version: version);
        ngx.documents.single.owner = 99;
        await client.getJson('/api/documents/1/');
        final announced = <InstanceError>[];
        client.permissionErrors.listen(announced.add);

        await expectLater(
          repository().editPages(1, const [PageEdit(1, rotate: 90)]),
          throwsA(isA<DocumentOwnerOnlyError>()),
        );
        await pumpEventQueue();
        expect(announced, [isA<ForbiddenError>()]);

        await expectLater(
          repository().splitPages(1, const [
            [PageEdit(1)],
            [PageEdit(2)],
          ], deleteOriginal: true),
          throwsA(isA<DocumentOwnerOnlyError>()),
        );
        await pumpEventQueue();
        expect(announced, [isA<ForbiddenError>(), isA<ForbiddenError>()]);
      });
    }

    test('3.x: merges with the merge endpoint, followed by its task', () async {
      connect(version: '3.0.0');
      ngx.documents = [
        FakeNgxDocument(id: 1, title: 'Letter', owner: 3),
        FakeNgxDocument(id: 2, title: 'Appendix', owner: 3),
      ];
      await client.getJson('/api/documents/1/');

      final result = await repository().mergeDocuments(
        [2, 1],
        title: 'Ignored',
        deleteOriginals: true,
      );

      final request = ngx.requests.last;
      expect(request.uri.path, '/api/documents/merge/');
      // The Instance names the result itself: no title is sent.
      expect(request.data, {
        'documents': [2, 1],
        'metadata_document_id': 2,
        'delete_originals': true,
        'archive_fallback': true,
      });
      final queued = (result as PageMergeQueued).queued;
      expect(queued.taskId, 'merge-1');
      expect(
        await repository().checkProgress(2, queued),
        isA<PageEditRunning>(),
      );
      ngx.finishTask('merge-1');
      expect(await repository().checkProgress(2, queued), isA<PageEditDone>());
    });

    test('2.x: merges with bulk_edit, without a task to follow', () async {
      connect(version: '2.16.0');
      ngx.documents = [
        FakeNgxDocument(id: 1, title: 'Letter'),
        FakeNgxDocument(id: 2, title: 'Appendix'),
        FakeNgxDocument(id: 3, title: 'Cover'),
      ];

      final result = await repository().mergeDocuments([
        3,
        1,
        2,
      ], deleteOriginals: false);

      final request = ngx.requests.last;
      expect(request.uri.path, '/api/documents/bulk_edit/');
      expect(request.data, {
        'documents': [3, 1, 2],
        'method': 'merge',
        'parameters': {
          'metadata_document_id': 3,
          'delete_originals': false,
          'archive_fallback': true,
        },
      });
      expect((result as PageMergeQueued).queued.taskId, isNull);
      expect(ngx.documents.first.title, 'Cover (merged)');
    });

    test('moving the originals to the Trash needs to own them all', () async {
      connect(version: '2.20.0');
      ngx.documents = [
        FakeNgxDocument(id: 1, title: 'Mine', owner: 3),
        FakeNgxDocument(id: 2, title: 'Theirs', owner: 99),
      ];

      await expectLater(
        repository().mergeDocuments([1, 2], deleteOriginals: true),
        throwsA(isA<ForbiddenError>()),
      );
      // Keeping them is allowed.
      await repository().mergeDocuments([1, 2], deleteOriginals: false);
      expect(ngx.merges, hasLength(1));
    });

    for (final version in ['3.0.0', '2.20.0']) {
      test('$version: a lost answer leaves the result open', () async {
        connect(version: version);
        ngx
          ..documents = [
            FakeNgxDocument(id: 1, title: 'Scan', pageCount: 3, owner: 3),
            FakeNgxDocument(id: 2, title: 'Letter', owner: 3),
          ]
          ..loseAnswer = (request) =>
              request.method == 'POST' ? FakeLostAnswer.timeout : null;

        final open = throwsA(isA<PageAnswerLost>());
        await expectLater(
          repository().mergeDocuments([1, 2], deleteOriginals: false),
          open,
        );
        await expectLater(
          repository().splitPages(1, const [
            [PageEdit(1)],
            [PageEdit(2)],
          ], deleteOriginal: false),
          open,
        );
        await expectLater(repository().editPages(1, const [PageEdit(1)]), open);
        final posts = ngx.requests.where((r) => r.method == 'POST');
        expect(posts, hasLength(3));
        for (final request in posts) {
          expect(request.receiveTimeout, pageRequestTimeout);
        }
      });
    }

    test('has no Undo', () {
      connect(version: '3.0.0');

      expect(
        () => repository().undo(1, const PageEditStored(previousVersion: 1)),
        throwsUnsupportedError,
      );
    });
  });
}
