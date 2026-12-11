import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/paperless_ngx_client.dart';
import 'package:paperless_ai/features/documents/data/document_query.dart';
import 'package:paperless_ai/features/documents/data/document_update.dart';
import 'package:paperless_ai/features/documents/data/documents_repository.dart';
import 'package:paperless_ai/features/documents/data/paperless_ngx/paperless_ngx_documents_json.dart';
import 'package:paperless_ai/features/documents/data/paperless_ngx/paperless_ngx_documents_repository.dart';
import 'package:paperless_ai/features/metadata/data/metadata_repository.dart';
import 'package:paperless_ai/features/metadata/data/paperless_ngx/paperless_ngx_metadata_repository.dart';

import '../../../../support/fake_app_cache.dart';
import '../../../../support/fake_ngx_instance.dart';
import '../../../../support/fake_pinned_documents_store.dart';

void main() {
  late FakeNgxInstance ngx;
  late FakeAppCache cache;
  late FakePinnedDocumentsStore pinned;

  PaperlessNgxClient client() => PaperlessNgxClient(
    url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
    token: FakeNgxInstance.validToken,
    httpAdapter: ngx,
  );

  DocumentsRepository repository() => PaperlessNgxDocumentsRepository(
    client: client(),
    cache: cache,
    pinnedDocuments: pinned,
  );

  Map<String, String> lastQuery(String path) =>
      ngx.requests.lastWhere((r) => r.uri.path == path).uri.queryParameters;

  setUp(() {
    ngx = FakeNgxInstance()
      ..tags = const [
        FakeNgxItem(id: 1, name: 'Invoice', color: '#ff0000'),
        FakeNgxItem(id: 2, name: 'Tax'),
      ]
      ..correspondents = const [FakeNgxItem(id: 5, name: 'ACME')]
      ..documentTypes = const [FakeNgxItem(id: 7, name: 'Bill')]
      ..customFields = const [
        FakeNgxItem(id: 9, name: 'Amount', dataType: 'monetary'),
      ]
      ..documents = [
        FakeNgxDocument(
          id: 1,
          title: 'Power bill',
          created: '2026-01-10',
          added: '2026-01-11T08:00:00+01:00',
          tags: [1, 2],
          correspondent: 5,
          documentType: 7,
          content: 'Electricity for January',
          customFields: [
            {'field': 9, 'value': 'EUR12.50'},
          ],
        ),
        FakeNgxDocument(
          id: 2,
          title: 'Rent',
          created: '2026-02-01',
          added: '2026-02-02T08:00:00+01:00',
          tags: [1],
        ),
        FakeNgxDocument(
          id: 3,
          title: 'Holiday photo',
          created: '2026-03-05',
          added: '2026-03-05T18:00:00+01:00',
          mimeType: 'image/png',
          hasArchive: false,
        ),
      ];
    cache = FakeAppCache();
    pinned = FakePinnedDocumentsStore();
  });

  group('query parameters', () {
    test('list the newest created first by default', () {
      expect(paperlessNgxDocumentQueryParameters(const DocumentQuery()), {
        'ordering': '-created',
      });
    });

    test('map search, sort, filters and day ranges to the v9 filter set', () {
      final query = DocumentQuery(
        sort: const DocumentSort(DocumentSortField.title, descending: false),
        text: '  power  ',
        tags: const TagFilter([1, 2]),
        correspondentIds: const [5, 6],
        documentTypeIds: const [7],
        created: DayRange(
          from: DateTime(2026, 1, 1),
          to: DateTime(2026, 1, 31),
        ),
        added: DayRange(from: DateTime(2026, 2, 1), to: DateTime(2026, 2, 28)),
        libraryId: 3,
      );
      expect(paperlessNgxDocumentQueryParameters(query), {
        'ordering': 'title',
        'query': 'power',
        'tags__id__all': '1,2',
        'correspondent__id__in': '5,6',
        'document_type__id__in': '7',
        'created__gte': '2026-01-01',
        'created__lte': '2026-01-31',
        'added__date__gte': '2026-02-01',
        'added__date__lte': '2026-02-28',
      });
    });

    test('sort by added, descending', () {
      expect(
        paperlessNgxOrdering(
          const DocumentSort(DocumentSortField.added, descending: true),
        ),
        '-added',
      );
    });
  });

  group('list', () {
    test('reads rows with created, added, ids and type', () async {
      final page = await repository().fetchPage(const DocumentQuery());

      expect(page.items.map((d) => d.id), [3, 2, 1]);
      expect(page.count, 3);
      final bill = page.items.last;
      expect(bill.title, 'Power bill');
      expect(bill.created, DateTime(2026, 1, 10));
      expect(bill.added, DateTime.parse('2026-01-11T07:00:00Z').toLocal());
      expect(bill.tagIds, [1, 2]);
      expect(bill.correspondentId, 5);
      expect(bill.documentTypeId, 7);
      expect(bill.mimeType, 'application/pdf');
      expect(bill.snippet, isNull);
      expect(lastQuery('/api/documents/')['ordering'], '-created');
    });

    test('asks only for the fields a row reads', () async {
      await repository().fetchPage(const DocumentQuery());
      expect(
        lastQuery('/api/documents/')['fields'],
        paperlessNgxDocumentRowFields,
      );
    });

    test('pages with page_size and page numbers', () async {
      final first = await repository().fetchPage(
        const DocumentQuery(),
        limit: 2,
      );
      expect(first.items.map((d) => d.id), [3, 2]);
      expect(first.nextCursor, isNotNull);
      expect(lastQuery('/api/documents/')['page_size'], '2');

      final second = await repository().fetchPage(
        const DocumentQuery(),
        cursor: first.nextCursor,
        limit: 2,
      );
      expect(second.items.map((d) => d.id), [1]);
      expect(second.nextCursor, isNull);
      expect(lastQuery('/api/documents/')['page'], '2');
    });

    test('searches the full text and marks the hit in the snippet', () async {
      final page = await repository().fetchPage(
        const DocumentQuery(text: 'electricity'),
      );
      expect(page.items.map((d) => d.id), [1]);
      expect(page.items.single.snippet, 'found <mark>electricity</mark> here');
    });

    test('filters by tags (all of them), correspondent and type', () async {
      Future<List<int>> ids(DocumentQuery q) async => [
        for (final d in (await repository().fetchPage(q)).items) d.id,
      ];

      expect(await ids(const DocumentQuery(tags: TagFilter([1]))), [2, 1]);
      expect(await ids(const DocumentQuery(tags: TagFilter([1, 2]))), [1]);
      expect(await ids(const DocumentQuery(correspondentIds: [5])), [1]);
      expect(await ids(const DocumentQuery(documentTypeIds: [7])), [1]);
    });

    test('filters created and added by day', () async {
      final created = await repository().fetchPage(
        DocumentQuery(
          created: DayRange(
            from: DateTime(2026, 2, 1),
            to: DateTime(2026, 2, 1),
          ),
        ),
      );
      expect(created.items.map((d) => d.id), [2]);

      final added = await repository().fetchPage(
        DocumentQuery(added: DayRange(from: DateTime(2026, 3, 1))),
      );
      expect(added.items.map((d) => d.id), [3]);
    });
  });

  group('metadata', () {
    test('reads each of the four lists in one page, in parallel', () async {
      ngx.tags = [
        for (var id = 1; id <= 1542; id++) FakeNgxItem(id: id, name: 'Tag $id'),
      ];
      final metadata = await repository().fetchMetadata();

      expect(metadata.tags, hasLength(1542));
      expect(metadata.correspondentName(5), 'ACME');
      expect(metadata.documentTypeName(7), 'Bill');
      expect(metadata.customField(9)!.dataType, 'monetary');
      for (final path in [
        '/api/tags/',
        '/api/correspondents/',
        '/api/document_types/',
        '/api/custom_fields/',
      ]) {
        final requests = ngx.requests.where((r) => r.uri.path == path);
        expect(requests, hasLength(1), reason: path);
        expect(
          requests.single.uri.queryParameters['page_size'],
          '${PaperlessNgxClient.maxPageSize}',
        );
      }
    });

    test('resolves ids to names and colours', () async {
      final metadata = await repository().fetchMetadata();
      expect(metadata.tagName(1), 'Invoice');
      expect(metadata.tag(1)!.color, const Color(0xFFFF0000));
      expect(metadata.tag(1)!.documentCount, 2);
    });

    test('a list the user may not see stays empty', () async {
      ngx.users[0] = FakeNgxUser(
        id: 3,
        username: FakeNgxInstance.validUsername,
        password: FakeNgxInstance.validPassword,
        token: FakeNgxInstance.validToken,
        permissions: allNgxDocumentPermissions
            .where((p) => p != 'documents.view_customfield')
            .toSet(),
      );
      final metadata = await repository().fetchMetadata();
      expect(metadata.customFields, isEmpty);
      expect(metadata.tags, hasLength(2));
    });

    test('the metadata repository reads one kind', () async {
      final items = await PaperlessNgxMetadataRepository(client())
          .fetch(MetadataKind.correspondents);
      expect(items.single.name, 'ACME');
      expect(items.single.documentCount, 1);
    });
  });

  group('filter counts', () {
    test('are the global counts, exact without filters', () async {
      final facets = await repository().fetchFacets(const DocumentQuery());
      expect(facets.tagCount(1), 2);
      expect(facets.tagCount(2), 1);
      expect(facets.correspondentCount(5), 1);
      expect(facets.documentTypeCount(7), 1);
      expect(facets.total, 3);
      expect(facets.approximate, isFalse);
    });

    test('are exact for a filtered query, from selection_data', () async {
      final facets = await repository().fetchFacets(
        const DocumentQuery(text: 'rent'),
      );
      expect(facets.tagCount(1), 1);
      expect(facets.tagCount(2), 0);
      expect(facets.correspondentCount(5), 0);
      expect(facets.approximate, isFalse);
      expect(facets.total, 1);
      expect(facets.totalApproximate, isFalse);

      final selection = ngx.requests.singleWhere(
        (r) => r.uri.path == '/api/documents/selection_data/',
      );
      expect(selection.data, {
        'documents': [2],
      });
      final page = ngx.requests.singleWhere(
        (r) => r.uri.path == '/api/documents/',
      );
      expect(page.uri.queryParameters['page_size'], '1');
      expect(page.uri.queryParameters['query'], 'rent');
    });

    test('count the Documents added in a range exactly', () async {
      final facets = await repository().fetchFacets(
        DocumentQuery(
          added: DayRange(
            from: DateTime(2026, 2, 1),
            to: DateTime(2026, 3, 31),
          ),
        ),
      );
      expect(facets.total, 2);
      expect(facets.tagCount(1), 1);
      expect(facets.approximate, isFalse);
    });

    test(
      'a query nothing matches counts nothing, without selection_data',
      () async {
        final facets = await repository().fetchFacets(
          const DocumentQuery(text: 'nothing like this'),
        );
        expect(facets.total, 0);
        expect(facets.tagCount(1), isNull);
        expect(facets.approximate, isFalse);
        expect(
          ngx.requests.where(
            (r) => r.uri.path == '/api/documents/selection_data/',
          ),
          isEmpty,
        );
      },
    );

    test('fall back to the global counts when selection_data fails', () async {
      ngx.failRequest = (r) =>
          r.uri.path == '/api/documents/selection_data/' ? 500 : null;
      final facets = await repository().fetchFacets(
        const DocumentQuery(text: 'rent'),
      );
      expect(facets.tagCount(1), 2);
      expect(facets.approximate, isTrue);
      expect(facets.total, 1);
      expect(facets.totalApproximate, isFalse);
    });

    test('on API version 10 come inline with the page', () async {
      ngx.apiVersions = {10};
      final facets = await repository().fetchFacets(
        const DocumentQuery(text: 'rent'),
      );
      expect(facets.tagCount(1), 1);
      expect(facets.tagCount(2), 0);
      expect(facets.total, 1);
      expect(facets.approximate, isFalse);

      expect(lastQuery('/api/documents/')['include_selection_data'], 'true');
      expect(
        ngx.requests.where(
          (r) => r.uri.path == '/api/documents/selection_data/',
        ),
        isEmpty,
      );
    });

    test('on API version 10 are global without filters', () async {
      ngx.apiVersions = {10};
      final facets = await repository().fetchFacets(const DocumentQuery());
      expect(facets.tagCount(1), 2);
      expect(facets.total, 3);
      expect(facets.approximate, isFalse);
      expect(
        lastQuery('/api/documents/').containsKey('include_selection_data'),
        isFalse,
      );
    });

    test('reuse the metadata already read', () async {
      final repo = repository();
      await repo.fetchMetadata();
      final before = ngx.requests.length;
      await repo.fetchFacets(const DocumentQuery());
      await repo.fetchFacets(const DocumentQuery(text: 'rent'));
      expect(ngx.requests.length - before, 3);
    });
  });

  group('count', () {
    test('reads the count of a one-Document page holding only its id, '
        'without names or counts per tag', () async {
      final count = await repository().countDocuments(
        DocumentQuery(tags: TagFilter([1])),
      );

      expect(count, const DocumentCount(2));
      final page = ngx.requests.single;
      expect(page.uri.path, '/api/documents/');
      expect(page.uri.queryParameters, {
        'tags__id__all': '1',
        'page_size': '1',
        'fields': 'id',
      });
    });
  });

  group('detail', () {
    test('reads file name, content, archive and Custom Field values', () async {
      final detail = await repository().fetchDocument(1);
      expect(detail.title, 'Power bill');
      expect(detail.originalFileName, 'Power bill.pdf');
      expect(detail.content, 'Electricity for January');
      expect(detail.hasArchive, isTrue);
      expect(detail.customFields.single.fieldId, 9);
      expect(detail.customFields.single.value, 'EUR12.50');
      expect(detail.noteCount, 0);
    });

    test('a Document without an archive says so', () async {
      final detail = await repository().fetchDocument(3);
      expect(detail.hasArchive, isFalse);
      expect(detail.mimeType, 'image/png');
    });

    test('an unknown Document is not found', () async {
      await expectLater(
        repository().fetchDocument(99),
        throwsA(isA<NotFoundError>()),
      );
    });
  });

  group('files', () {
    test('the file is the archived PDF, cached afterwards', () async {
      final repo = repository();
      final file = await repo.file(1);
      expect(file.isPdf, isTrue);
      expect(file.bytes, FakeNgxInstance.fileBytes(1));
      expect(ngx.requests.last.uri.path, '/api/documents/1/download/');

      final again = await repo.file(1);
      expect(again.isPdf, isTrue);
      expect(
        ngx.requests.where((r) => r.uri.path == '/api/documents/1/download/'),
        hasLength(1),
      );
    });

    test('without an archive the original file is served and recognised, '
        'also from the cache', () async {
      final repo = repository();
      final file = await repo.file(3);
      expect(file.isImage, isTrue);
      expect(file.mimeType, 'image/png');
      expect((await repo.file(3)).mimeType, 'image/png');
    });

    test('the thumbnail is WebP from /thumb/, cached afterwards', () async {
      final repo = repository();
      final thumb = await repo.thumbnail(2);
      expect(thumb, FakeNgxInstance.thumbnailBytes(2));
      expect(String.fromCharCodes(thumb.sublist(8, 12)), 'WEBP');
      await repo.thumbnail(2);
      expect(
        ngx.requests.where((r) => r.uri.path == '/api/documents/2/thumb/'),
        hasLength(1),
      );
    });

    test('a pinned Document is read from the device', () async {
      pinned.files[2] = FakeNgxInstance.fileBytes(2);
      await repository().file(2);
      expect(
        ngx.requests.where((r) => r.uri.path.contains('/download/')),
        isEmpty,
      );
    });
  });

  group('bulk edit', () {
    List<Object?> bulkBodies() => [
      for (final r in ngx.requests)
        if (r.uri.path == '/api/documents/bulk_edit/') r.data,
    ];

    for (final version in ['2.20.0', '3.0.0']) {
      group('on $version', () {
        setUp(() => ngx.version = version);

        test('adds and removes tags by id, always sending both keys', () async {
          final result = await repository().bulkEdit([
            2,
            3,
          ], const DocumentBulkEdit(addTags: ['Tax']));
          expect(result.allSucceeded, isTrue);
          expect(result.succeeded, [2, 3]);
          expect(bulkBodies().single, {
            'documents': [2, 3],
            'method': 'modify_tags',
            'parameters': {
              'add_tags': [2],
              'remove_tags': <int>[],
            },
          });
          expect(ngx.documents[1].tags, [1, 2]);
          expect(ngx.documents[2].tags, [2]);

          await repository().bulkEdit([
            1,
            2,
          ], const DocumentBulkEdit(removeTags: ['Invoice']));
          expect(bulkBodies().last, {
            'documents': [1, 2],
            'method': 'modify_tags',
            'parameters': {
              'add_tags': <int>[],
              'remove_tags': [1],
            },
          });
          expect(ngx.documents[0].tags, [2]);
          expect(ngx.documents[1].tags, [2]);
        });

        test('sets and clears the correspondent', () async {
          await repository().bulkEdit([
            2,
            3,
          ], const DocumentBulkEdit(correspondent: MetadataChange('ACME')));
          expect(bulkBodies().single, {
            'documents': [2, 3],
            'method': 'set_correspondent',
            'parameters': {'correspondent': 5},
          });
          expect(ngx.documents[2].correspondent, 5);

          final result = await repository().bulkEdit([
            1,
          ], const DocumentBulkEdit(correspondent: MetadataChange(null)));
          expect(result.succeeded, [1]);
          expect(bulkBodies().last, {
            'documents': [1],
            'method': 'set_correspondent',
            'parameters': {'correspondent': null},
          });
          expect(ngx.documents[0].correspondent, isNull);
        });

        test('sets and clears the document type', () async {
          await repository().bulkEdit([
            3,
          ], const DocumentBulkEdit(documentType: MetadataChange('Bill')));
          expect(bulkBodies().single, {
            'documents': [3],
            'method': 'set_document_type',
            'parameters': {'document_type': 7},
          });
          expect(ngx.documents[2].documentType, 7);

          await repository().bulkEdit([
            1,
          ], const DocumentBulkEdit(documentType: MetadataChange(null)));
          expect(ngx.documents[0].documentType, isNull);
        });
      });
    }

    test('a refusal fails every selected Document', () async {
      ngx.documents[1].userCanChange = false;
      final result = await repository().bulkEdit([
        1,
        2,
      ], const DocumentBulkEdit(addTags: ['Tax']));
      expect(result.succeeded, isEmpty);
      expect(result.failed, [1, 2]);
      expect(result.failure, isA<NoSelectedDocumentPermissionError>());
      expect(ngx.documents[0].tags, [1, 2]);
    });

    test('a rejected request fails every selected Document', () async {
      final result = await repository().bulkEdit([
        1,
        99,
      ], const DocumentBulkEdit(documentType: MetadataChange('Bill')));
      expect(result.failed, [1, 99]);
      expect(result.failure, isA<BadRequestError>());
    });

    test('a name the metadata does not know fails without a request', () async {
      final result = await repository().bulkEdit([
        1,
      ], const DocumentBulkEdit(addTags: ['Unknown']));
      expect(result.failed, [1]);
      expect(bulkBodies(), isEmpty);
    });

    test('nothing selected sends nothing', () async {
      final result = await repository().bulkEdit(
        [],
        const DocumentBulkEdit(addTags: ['Tax']),
      );
      expect(result.succeeded, isEmpty);
      expect(result.failed, isEmpty);
      expect(bulkBodies(), isEmpty);
    });
  });

  group('ZIP download', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('ngx_zip_test');
    });
    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    test('sets no limit on the number of Documents', () {
      expect(repository().maxZipDocuments, isNull);
    });

    test('posts the ids for their originals and streams the ZIP', () async {
      final target = File('${dir.path}/out.zip');
      final progress = <(int, int)>[];
      final downloaded = await repository().downloadZip(
        [1, 3],
        target: target,
        onProgress: (received, total) => progress.add((received, total)),
      );

      final request = ngx.requests.singleWhere(
        (r) => r.uri.path == '/api/documents/bulk_download/',
      );
      expect(request.method, 'POST');
      expect(request.data, {
        'documents': [1, 3],
        'content': 'originals',
      });
      expect(await target.readAsBytes(), ngx.zipDownloadBytes);
      expect(downloaded.fileName, 'documents.zip');
      expect(downloaded.contentType, 'application/zip');
      expect(progress.last, (22, 22));
    });

    test('a Document the user may not view refuses the whole ZIP', () async {
      ngx.documents[1].userCanView = false;
      final target = File('${dir.path}/out.zip');
      await expectLater(
        repository().downloadZip([1, 2], target: target),
        throwsA(isA<NoSelectedDocumentPermissionError>()),
      );
      expect(await target.exists(), isFalse);
    });

    test('cancelling stops the stream and removes the partial file', () async {
      final chunks = StreamController<Uint8List>();
      ngx.zipDownloadStream = chunks;
      final target = File('${dir.path}/out.zip');
      final cancel = InstanceCancelToken();
      final download = repository().downloadZip(
        [1],
        target: target,
        cancelToken: cancel,
        onProgress: (received, total) => cancel.cancel(),
      );
      chunks.add(Uint8List.fromList([1, 2, 3]));

      await expectLater(download, throwsA(isA<InstanceRequestCancelled>()));
      expect(await target.exists(), isFalse);
      expect(ngx.zipDownloadCancellations, 1);
      await chunks.close();
    });
  });
}
