import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/documents/data/document.dart';
import 'package:paperless_ai/features/documents/data/document_query.dart';
import 'package:paperless_ai/features/documents/data/documents_repository.dart';

import '../../../support/fake_app_cache.dart';
import '../../../support/fake_instance.dart';

void main() {
  late FakeInstance instance;
  late FakeAppCache cache;

  DocumentsRepository repository() => DocumentsRepository(
    client: InstanceClient(
      url: InstanceUrl.parse(FakeInstance.baseUrl),
      apiKey: FakeInstance.validKey,
      httpAdapter: instance,
    ),
    cache: cache,
  );

  setUp(() {
    instance = FakeInstance();
    cache = FakeAppCache();
  });

  group('document query', () {
    test('lists the newest created Documents first by default', () {
      expect(const DocumentQuery().toQueryParameters(), {'sort': '-created'});
    });

    test('sends every sort in both directions', () {
      String sortOf(DocumentSortField field, {required bool descending}) =>
          DocumentQuery(sort: DocumentSort(field, descending: descending))
              .toQueryParameters()['sort']!;

      expect(sortOf(DocumentSortField.created, descending: false), 'created');
      expect(sortOf(DocumentSortField.added, descending: true), '-added');
      expect(sortOf(DocumentSortField.added, descending: false), 'added');
      expect(sortOf(DocumentSortField.title, descending: false), 'title');
      expect(sortOf(DocumentSortField.title, descending: true), '-title');
    });

    test('sends filters in the Instance format and leaves out empty ones', () {
      final query = DocumentQuery(
        text: ' invoice ',
        tags: const TagFilter([5, 7]),
        correspondentIds: const [3],
        documentTypeIds: const [1, 4],
        created: DayRange(
          from: DateTime(2026, 1, 2),
          to: DateTime(2026, 12, 31),
        ),
        added: DayRange(from: DateTime(2026, 3, 4)),
        libraryId: 3,
      );

      expect(query.toQueryParameters(), {
        'sort': '-created',
        'q': 'invoice',
        'tags': '5,7',
        'correspondent': '3',
        'documentType': '1,4',
        'createdFrom': '2026-01-02',
        'createdTo': '2026-12-31',
        'addedFrom': '2026-03-04',
        'library': '3',
      });
    });

    test('tags matching all or none go in their own parameter', () {
      Map<String, String> sent(TagMatch match) =>
          DocumentQuery(tags: TagFilter(const [9, 2], match: match))
              .toQueryParameters()
            ..remove('sort');

      expect(sent(TagMatch.all), {'tagsAll': '9,2'});
      expect(sent(TagMatch.none), {'tagsNone': '9,2'});
    });

    test('queries with the same values are equal', () {
      expect(
        const DocumentQuery(tags: TagFilter([1, 2])),
        DocumentQuery(tags: TagFilter([1, 2].toList())),
      );
      expect(
        const DocumentQuery().copyWith(
          sort: const DocumentSort(DocumentSortField.title, descending: false),
        ),
        isNot(const DocumentQuery()),
      );
    });
  });

  group('document pages', () {
    test('reads the rows of a page with their metadata ids', () async {
      instance.documents = const [
        FakeDocument(
          42,
          title: 'Invoice ACME',
          created: '2026-10-03',
          correspondent: 3,
          documentType: 1,
          tags: [5, 7],
          status: 'failed',
        ),
      ];

      final page = await repository().fetchPage(const DocumentQuery());

      final row = page.items.single;
      expect(row.id, 42);
      expect(row.title, 'Invoice ACME');
      expect(row.created, DateTime(2026, 10, 3));
      expect(row.correspondentId, 3);
      expect(row.documentTypeId, 1);
      expect(row.tagIds, [5, 7]);
      expect(row.status, ProcessingStatus.failed);
      expect(page.isLast, isTrue);
    });

    test('sends the query with every page', () async {
      instance.documents = [for (var id = 1; id <= 3; id++) FakeDocument(id)];
      const query = DocumentQuery(
        sort: DocumentSort(DocumentSortField.title, descending: false),
      );

      final first = await repository().fetchPage(query, limit: 2);
      final second = await repository().fetchPage(
        query,
        cursor: first.nextCursor,
        limit: 2,
      );

      expect(second.items.map((r) => r.id), [3]);
      expect(instance.requests.last.uri.queryParameters['sort'], 'title');
    });
  });

  group('metadata', () {
    test('names tags, correspondents and document types by id', () async {
      instance
        ..tags = const [FakeMetadataItem(5, 'Invoice', color: '#a6cee3')]
        ..correspondents = const [FakeMetadataItem(3, 'ACME Corp')]
        ..documentTypes = const [FakeMetadataItem(1, 'Bill')];

      final metadata = await repository().fetchMetadata();

      expect(metadata.tagName(5), 'Invoice');
      expect(metadata.correspondentName(3), 'ACME Corp');
      expect(metadata.documentTypeName(1), 'Bill');
      expect(metadata.tagName(99), isNull);
      expect(metadata.tag(5)!.color, const Color(0xFFA6CEE3));
    });

    test('a tag colour that is no #rrggbb is left out', () async {
      instance.tags = const [FakeMetadataItem(5, 'Invoice', color: 'teal')];

      final metadata = await repository().fetchMetadata();

      expect(metadata.tag(5)!.color, isNull);
    });

    test('tells apart equal ids from different Libraries', () async {
      instance.correspondents = const [
        FakeMetadataItem(3, 'ACME Household', libraryId: 1),
        FakeMetadataItem(3, 'ACME Family', libraryId: 2),
      ];

      final metadata = await repository().fetchMetadata();

      expect(metadata.correspondentName(3, libraryId: 2), 'ACME Family');
      expect(metadata.correspondentName(3, libraryId: 1), 'ACME Household');
    });
  });

  group('thumbnails', () {
    test('are fetched once with the key only in the header, then served '
        'from the cache', () async {
      instance.documents = const [FakeDocument(42)];

      final first = await repository().thumbnail(42);
      final second = await repository().thumbnail(42);

      expect(first, FakeInstance.thumbnailBytes(42));
      expect(second, FakeInstance.thumbnailBytes(42));
      final thumbRequests = instance.requests.where(
        (r) => r.uri.path.endsWith('/thumb'),
      );
      expect(thumbRequests, hasLength(1));
      expect(thumbRequests.single.headers['x-api-key'], FakeInstance.validKey);
      expect(
        thumbRequests.single.uri.toString(),
        isNot(contains(FakeInstance.validKey)),
      );
      expect(cache.entries.keys, ['thumb/42']);
    });

    test('a missing thumbnail is reported and not cached', () async {
      instance.documents = const [FakeDocument(42, hasThumbnail: false)];

      await expectLater(
        repository().thumbnail(42),
        throwsA(isA<NotFoundError>()),
      );
      expect(cache.entries, isEmpty);
    });
  });
}
