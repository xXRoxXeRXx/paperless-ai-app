import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/trash/data/paperless_ai/paperless_ai_trash_repository.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/trash/data/trash_repository.dart';

import '../../../support/fake_app_cache.dart';
import '../../../support/fake_instance.dart';

void main() {
  late FakeInstance instance;
  late FakeAppCache cache;
  late TrashRepository repository;

  final deletedAtMs = DateTime.utc(2026, 11, 20, 14, 30).millisecondsSinceEpoch;
  final purgeAtMs = DateTime.utc(2026, 12, 20, 14, 30).millisecondsSinceEpoch;

  setUp(() {
    instance = FakeInstance()
      ..trashedDocuments = [
        FakeTrashedDocument(
          const FakeDocument(10, title: 'Old Invoice', libraryId: 1),
          deletedAt: deletedAtMs,
          deletedBy: 'anna',
          purgeAt: purgeAtMs,
        ),
        FakeTrashedDocument(
          const FakeDocument(11, title: 'Draft Contract', libraryId: 2),
          deletedAt: deletedAtMs - 3600 * 1000,
          deletedBy: null,
          purgeAt: null,
        ),
      ];
    cache = FakeAppCache();
    repository = PaperlessAiTrashRepository(
      client: InstanceClient(
        url: InstanceUrl.parse(FakeInstance.baseUrl),
        apiKey: FakeInstance.validKey,
        httpAdapter: instance,
      ),
      cache: cache,
    );
  });

  group('parsePaperlessAiTrashedDocument', () {
    test('parses Document fields and deletion metadata', () {
      final parsed = parsePaperlessAiTrashedDocument({
        'id': 10,
        'title': 'Old Invoice',
        'created': '2026-10-03',
        'correspondent': 3,
        'library_id': 1,
        'deletedAt': deletedAtMs,
        'deletedBy': 'anna',
        'purgeAt': purgeAtMs,
      });

      expect(parsed, isNotNull);
      expect(parsed!.id, 10);
      expect(parsed.title, 'Old Invoice');
      expect(parsed.libraryId, 1);
      expect(parsed.correspondentId, 3);
      expect(parsed.deletedAt?.toUtc(), DateTime.utc(2026, 11, 20, 14, 30));
      expect(parsed.deletedBy, 'anna');
      expect(parsed.purgeAt?.toUtc(), DateTime.utc(2026, 12, 20, 14, 30));
    });

    test('returns null when id is missing', () {
      expect(parsePaperlessAiTrashedDocument({'title': 'No id'}), isNull);
    });
  });

  group('TrashRepository', () {
    test('fetchTrash returns trashed Documents from GET /api/trash', () async {
      final page = await repository.fetchTrash();
      final items = page.items;

      expect(page.total, 2);

      expect(items.map((d) => d.id), [10, 11]);
      expect(items.first.deletedBy, 'anna');
      expect(items.last.deletedBy, isNull);
      expect(items.last.purgeAt, isNull);
    });

    test(
      'restore posts to /api/documents/bulk and reports partial failures',
      () async {
        instance.failRestoreIds = {11};

        final result = await repository.restore([10, 11]);

        expect(result.succeeded, [10]);
        expect(result.failedIds, [11]);
        expect(result.allSucceeded, isFalse);
        expect(result.noneSucceeded, isFalse);
        expect(instance.trashedDocuments.map((t) => t.document.id), [11]);
      },
    );

    test('purge posts to /api/trash/purge and removes cached file and thumb '
        'only for purged Documents', () async {
      await cache.write('file/10', Uint8List.fromList([1, 2]));
      await cache.write('thumb/10', Uint8List.fromList([3, 4]));
      await cache.write('file/11', Uint8List.fromList([5, 6]));
      await cache.write('thumb/11', Uint8List.fromList([7, 8]));
      instance.failPurgeIds = {11};

      final result = await repository.purge([10, 11]);

      expect(result.succeeded, [10]);
      expect(result.failedIds, [11]);
      expect(await cache.read('file/10'), isNull);
      expect(await cache.read('thumb/10'), isNull);
      expect(await cache.read('file/11'), isNotNull);
      expect(await cache.read('thumb/11'), isNotNull);
    });

    test('emptyTrash purges the listed Documents by id', () async {
      await cache.write('file/10', Uint8List.fromList([1, 2]));

      final result = await repository.emptyTrash(listedIds: [10]);

      expect(result.succeeded, [10]);
      expect(instance.trashedDocuments.map((t) => t.document.id), [11]);
      expect(await cache.read('file/10'), isNull);
    });
  });
}
