import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/paperless_ngx_client.dart';
import 'package:paperless_ai/features/documents/data/document_binary_cache.dart';
import 'package:paperless_ai/features/trash/data/paperless_ngx/paperless_ngx_trash_repository.dart';
import 'package:paperless_ai/features/trash/data/trash_repository.dart';

import '../../../support/fake_app_cache.dart';
import '../../../support/fake_ngx_instance.dart';

void main() {
  late FakeNgxInstance ngx;
  late FakeAppCache cache;

  TrashRepository repository() => PaperlessNgxTrashRepository(
    client: PaperlessNgxClient(
      url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
      token: FakeNgxInstance.validToken,
      httpAdapter: ngx,
    ),
    cache: cache,
  );

  FakeNgxDocument trashed(
    int id,
    String title,
    String deletedAt, {
    int? owner,
  }) =>
      FakeNgxDocument(id: id, title: title, owner: owner, deletedAt: deletedAt);

  setUp(() {
    cache = FakeAppCache();
    ngx = FakeNgxInstance()
      ..trashed = [
        trashed(10, 'Old invoice', '2026-11-20T14:30:00Z'),
        trashed(11, 'Draft', '2026-11-25T08:00:00Z', owner: 3),
        trashed(12, 'Not mine', '2026-11-26T08:00:00Z', owner: 9),
      ];
  });

  test('lists the trash with deletion and removal times', () async {
    final page = await repository().fetchTrash();
    final items = page.items;

    expect(page.total, 2);
    expect(items.map((i) => i.id), [11, 10]);
    expect(items.last.title, 'Old invoice');
    expect(items.last.deletedAt, DateTime.utc(2026, 11, 20, 14, 30).toLocal());
    expect(items.last.purgeAt, DateTime.utc(2026, 12, 20, 14, 30).toLocal());
    expect(items.last.deletedBy, isNull);
    final request = ngx.requests.firstWhere((r) => r.uri.path == '/api/trash/');
    expect(request.uri.queryParameters['page_size'], '250');
  });

  test('removal follows the trash_delay setting', () async {
    ngx.uiSettings = {'trash_delay': 7};
    final items = (await repository().fetchTrash()).items;

    expect(items.last.purgeAt, DateTime.utc(2026, 11, 27, 14, 30).toLocal());
  });

  test('restores Documents', () async {
    final result = await repository().restore([10, 11]);

    expect(result.succeeded, [10, 11]);
    expect(result.allSucceeded, isTrue);
    expect(ngx.requests.last.data, {
      'action': 'restore',
      'documents': [10, 11],
    });
    expect(ngx.trashed.map((d) => d.id), [12]);
    expect(ngx.documents.map((d) => d.id), containsAll([10, 11]));
  });

  test('deletes Documents forever and drops their cached files', () async {
    await cache.write(
      DocumentBinaryCache.fileKey(10),
      Uint8List.fromList([1, 2, 3]),
    );

    final result = await repository().purge([10]);

    expect(result.succeeded, [10]);
    expect(ngx.requests.last.data, {
      'action': 'empty',
      'documents': [10],
    });
    expect(ngx.trashed.map((d) => d.id), [11, 12]);
    expect(await cache.read(DocumentBinaryCache.fileKey(10)), isNull);
  });

  group('with more than one page in the trash', () {
    setUp(() {
      ngx.trashed = [
        for (var id = 100; id < 400; id++)
          trashed(id, 'Document $id', '2026-11-20T14:30:00Z'),
        trashed(12, 'Not mine', '2026-11-26T08:00:00Z', owner: 9),
      ];
    });

    test('lists one page with the total', () async {
      final page = await repository().fetchTrash();

      expect(page.items, hasLength(TrashRepository.maxLimit));
      expect(page.total, 300);
    });

    test('empties the whole trash without ids', () async {
      final page = await repository().fetchTrash();
      await cache.write(
        DocumentBinaryCache.fileKey(100),
        Uint8List.fromList([1, 2, 3]),
      );
      ngx.requests.clear();

      final result = await repository().emptyTrash(
        listedIds: [for (final item in page.items) item.id],
      );

      expect(ngx.requests.single.data, {'action': 'empty'});
      expect(result.succeeded, hasLength(300));
      expect(result.succeeded, containsAll([100, 399]));
      expect(ngx.trashed.map((d) => d.id), [12]);
      expect(await cache.read(DocumentBinaryCache.fileKey(100)), isNull);
    });
  });

  test('emptying without the permission is explained', () async {
    ngx.users[0] = FakeNgxUser(
      id: 3,
      username: FakeNgxInstance.validUsername,
      password: FakeNgxInstance.validPassword,
      token: FakeNgxInstance.validToken,
      permissions: const {'documents.view_document'},
    );

    await expectLater(
      repository().emptyTrash(listedIds: [10]),
      throwsA(isA<NoSelectedDocumentPermissionError>()),
    );
    expect(ngx.trashed, hasLength(3));
  });

  test('a refusal fails all Documents', () async {
    await expectLater(
      repository().restore([10, 12]),
      throwsA(isA<BadRequestError>()),
    );
    expect(ngx.trashed, hasLength(3));
  });

  test('nothing selected sends nothing', () async {
    final result = await repository().purge([]);

    expect(result.total, 0);
    expect(ngx.requests, isEmpty);
  });
}
