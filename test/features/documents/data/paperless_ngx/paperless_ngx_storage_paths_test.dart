import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/paperless_ngx_client.dart';
import 'package:paperless_ai/features/documents/data/document_query.dart';
import 'package:paperless_ai/features/documents/data/document_update.dart';
import 'package:paperless_ai/features/documents/data/documents_repository.dart';
import 'package:paperless_ai/features/documents/data/paperless_ngx/paperless_ngx_documents_json.dart';
import 'package:paperless_ai/features/documents/data/paperless_ngx/paperless_ngx_documents_repository.dart';

import '../../../../support/fake_app_cache.dart';
import '../../../../support/fake_ngx_instance.dart';

void main() {
  late FakeNgxInstance ngx;

  DocumentsRepository repository() => PaperlessNgxDocumentsRepository(
    client: PaperlessNgxClient(
      url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
      token: FakeNgxInstance.validToken,
      httpAdapter: ngx,
    ),
    cache: FakeAppCache(),
  );

  setUp(() {
    ngx = FakeNgxInstance()
      ..storagePaths = const [
        FakeNgxItem(id: 4, name: 'Taxes'),
        FakeNgxItem(id: 6, name: 'Household'),
      ]
      ..documents = [
        FakeNgxDocument(id: 1, title: 'Tax notice', storagePath: 4),
        FakeNgxDocument(id: 2, title: 'Power bill'),
      ];
  });

  test('the list asks for and reads the storage path', () async {
    final page = await repository().fetchPage(const DocumentQuery());
    final fields = ngx.requests
        .firstWhere((r) => r.uri.path == '/api/documents/')
        .uri
        .queryParameters['fields'];
    expect(fields!.split(','), contains('storage_path'));
    expect(
      {for (final row in page.items) row.id: row.storagePathId},
      {1: 4, 2: null},
    );
    expect((await repository().fetchDocument(1)).storagePathId, 4);
  });

  test('the metadata lists the storage paths', () async {
    final metadata = await repository().fetchMetadata();
    expect(
      [for (final p in metadata.storagePaths) p.name],
      ['Taxes', 'Household'],
    );
    expect(metadata.storagePathName(6), 'Household');
  });

  test('without the permission to view them there are none', () async {
    ngx.users[0] = FakeNgxUser(
      id: FakeNgxInstance.defaultUser.id,
      username: FakeNgxInstance.validUsername,
      password: FakeNgxInstance.validPassword,
      token: FakeNgxInstance.validToken,
      permissions: allNgxDocumentPermissions.difference({'view_storagepath'}),
    );
    expect((await repository().fetchMetadata()).storagePaths, isEmpty);
  });

  test('the list filters by several storage paths', () async {
    expect(
      paperlessNgxDocumentQueryParameters(
        const DocumentQuery(storagePathIds: [4, 6]),
      )['storage_path__id__in'],
      '4,6',
    );
    final page = await repository().fetchPage(
      const DocumentQuery(storagePathIds: [4]),
    );
    expect([for (final row in page.items) row.id], [1]);
  });

  test('an edit sets and clears the storage path by id', () async {
    final set = (await repository().updateDocument(
      2,
      const DocumentUpdate(storagePath: StoragePathChange(6)),
    )).document;
    expect(set.storagePathId, 6);
    final patch = ngx.requests.lastWhere((r) => r.method == 'PATCH').data;
    expect(patch, {'storage_path': 6});

    final cleared = (await repository().updateDocument(
      2,
      const DocumentUpdate(storagePath: StoragePathChange(null)),
    )).document;
    expect(cleared.storagePathId, isNull);
  });

  test('an edit without a storage path change leaves it out', () async {
    await repository().updateDocument(1, const DocumentUpdate(title: 'New'));
    final patch = ngx.requests.lastWhere((r) => r.method == 'PATCH').data;
    expect(patch, {'title': 'New'});
    expect(ngx.documents.first.storagePath, 4);
  });

  test('a bulk edit sets the storage path with set_storage_path', () async {
    final result = await repository().bulkEdit([
      1,
      2,
    ], const DocumentBulkEdit(storagePath: StoragePathChange(6)));
    expect(result.allSucceeded, isTrue);
    expect(ngx.bulkEdits.single, {
      'documents': [1, 2],
      'method': 'set_storage_path',
      'parameters': {'storage_path': 6},
    });
    expect([for (final d in ngx.documents) d.storagePath], [6, 6]);

    await repository().bulkEdit([
      1,
    ], const DocumentBulkEdit(storagePath: StoragePathChange(null)));
    expect(ngx.documents.first.storagePath, isNull);
  });
}
