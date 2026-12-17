import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/documents/data/document_query.dart';
import 'package:paperless_ai/features/documents/data/document_update.dart';
import 'package:paperless_ai/features/documents/data/documents_repository.dart';
import 'package:paperless_ai/features/documents/data/paperless_ai/paperless_ai_documents_json.dart';
import 'package:paperless_ai/features/documents/data/paperless_ai/paperless_ai_documents_repository.dart';

import '../../../support/fake_app_cache.dart';
import '../../../support/fake_instance.dart';

void main() {
  late FakeInstance instance;

  DocumentsRepository repository() => PaperlessAiDocumentsRepository(
    client: InstanceClient(
      url: InstanceUrl.parse(FakeInstance.baseUrl),
      apiKey: FakeInstance.validKey,
      httpAdapter: instance,
    ),
    cache: FakeAppCache(),
  );

  setUp(() {
    instance = FakeInstance()
      ..storagePaths = const [
        FakeMetadataItem(4, 'Taxes', libraryId: 1, documentCount: 1),
        FakeMetadataItem(6, 'Household', libraryId: 2),
      ]
      ..documents = const [
        FakeDocument(1, title: 'Tax notice', storagePath: 4),
        FakeDocument(2, title: 'Power bill'),
        FakeDocument(3, title: 'Rent', libraryId: 2),
      ];
  });

  test('the list and the detail read the storage path', () async {
    final page = await repository().fetchPage(const DocumentQuery());
    expect(
      {for (final row in page.items) row.id: row.storagePathId},
      {1: 4, 2: null, 3: null},
    );
    expect((await repository().fetchDocument(1)).storagePathId, 4);
  });

  test('the metadata lists the storage paths with their Library', () async {
    final metadata = await repository().fetchMetadata();
    expect(
      [for (final p in metadata.storagePaths) (p.id, p.libraryId)],
      [(4, 1), (6, 2)],
    );
    expect(metadata.inLibrary(2).storagePaths.single.name, 'Household');
  });

  test('Companion Mode has no storage paths', () async {
    instance.archiveMode = FakeArchiveMode.paperless;
    final metadata = await repository().fetchMetadata();
    expect(metadata.storagePaths, isEmpty);
    expect(metadata.documentTypes, isNotEmpty);
  });

  test('a release without the list has no storage paths', () async {
    instance.failRequest = (options) =>
        options.path.endsWith('/api/storage-paths') ? 404 : null;
    expect((await repository().fetchMetadata()).storagePaths, isEmpty);
  });

  test('other failures of the list are not hidden', () async {
    instance.failRequest = (options) =>
        options.path.endsWith('/api/storage-paths') ? 500 : null;
    await expectLater(
      repository().fetchMetadata(),
      throwsA(isA<InstanceError>()),
    );
  });

  test('the list filters by one storage path', () async {
    expect(
      paperlessAiDocumentQueryParameters(
        const DocumentQuery(storagePathIds: [4]),
      )['storagePath'],
      '4',
    );
    final page = await repository().fetchPage(
      const DocumentQuery(storagePathIds: [4]),
    );
    expect([for (final row in page.items) row.id], [1]);
  });

  test('an edit sets and clears the storage path by id', () async {
    final set = (await repository().updateDocument(
      2,
      const DocumentUpdate(storagePath: StoragePathChange(4)),
    )).document;
    expect(set.storagePathId, 4);
    expect(instance.documentEditRequests.last, {'storagePath': 4});

    final cleared = (await repository().updateDocument(
      2,
      const DocumentUpdate(storagePath: StoragePathChange(null)),
    )).document;
    expect(cleared.storagePathId, isNull);
    expect(instance.documentEditRequests.last, {'storagePath': null});
  });

  test('an edit without a storage path change leaves it out', () async {
    await repository().updateDocument(1, const DocumentUpdate(title: 'New'));
    expect(instance.documentEditRequests.last, {'title': 'New'});
  });

  test('a bulk edit sends edit.storagePath; another Library fails', () async {
    final result = await repository().bulkEdit([
      1,
      2,
      3,
    ], const DocumentBulkEdit(storagePath: StoragePathChange(4)));
    expect(instance.bulkEditRequests.single, {'storagePath': 4});
    expect(result.succeeded, [1, 2]);
    expect(result.failed, [3]);
    expect(result.firstError, isNotNull);

    final cleared = await repository().bulkEdit([
      1,
    ], const DocumentBulkEdit(storagePath: StoragePathChange(null)));
    expect(cleared.allSucceeded, isTrue);
    expect(instance.bulkEditRequests.last, {'storagePath': null});
  });
}
