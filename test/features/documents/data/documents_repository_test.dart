import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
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

  test('a tag colour that is no #rrggbb is left out', () async {
    instance.tags = const [FakeMetadataItem(5, 'Invoice', color: 'teal')];

    final metadata = await repository().fetchMetadata();

    expect(metadata.tag(5)!.color, isNull);
  });

  test('a missing thumbnail is reported and not cached', () async {
    instance.documents = const [FakeDocument(42, hasThumbnail: false)];

    await expectLater(
      repository().thumbnail(42),
      throwsA(isA<NotFoundError>()),
    );
    expect(cache.entries, isEmpty);
  });

  test('downloadZip requests GET /api/documents/download with ids and original=true', () async {
    final tempDir = await Directory.systemTemp.createTemp('repo_zip_test');
    addTearDown(() => tempDir.delete(recursive: true));
    final target = File('${tempDir.path}${Platform.pathSeparator}docs.zip');

    final result = await repository().downloadZip([12, 34], target: target);

    expect(result.file.path, target.path);
    expect(result.fileName, instance.zipDownloadFileName);
    expect(await target.readAsBytes(), instance.zipDownloadBytes);
    final req = instance.requests.single;
    expect(req.method, 'GET');
    expect(req.uri.path, '/api/documents/download');
    expect(req.uri.queryParameters, {'ids': '12,34', 'original': 'true'});
  });
}
