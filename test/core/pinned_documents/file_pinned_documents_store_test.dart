import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/pinned_documents/pinned_documents_store.dart';

void main() {
  late Directory root;
  late FilePinnedDocumentsStore store;
  late List<String> excluded;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('pinned_documents_test');
    addTearDown(() => root.delete(recursive: true));
    excluded = [];
    store = FilePinnedDocumentsStore(
      directory: () async => Directory('${root.path}/pinned_documents'),
      excludeFromBackup: (directory) async {
        expect(await directory.exists(), isTrue);
        excluded.add(directory.path);
      },
    );
  });

  test('starts empty before anything was pinned', () async {
    expect(await store.readAll(), isEmpty);
    expect(await store.readFile(42), isNull);
    expect(await store.readThumbnail(42), isNull);
  });

  test('keeps the pinned documents directory out of device backups', () async {
    await store.save(
      PinnedDocument(
        documentId: 1,
        title: 'Passport',
        pinnedAt: DateTime.utc(2026, 11, 20),
      ),
    );
    expect(excluded, ['${root.path}/pinned_documents']);

    await store.clear();
    excluded.clear();
    await store.save(
      PinnedDocument(
        documentId: 2,
        title: 'Insurance',
        pinnedAt: DateTime.utc(2026, 11, 21),
      ),
    );
    expect(excluded, ['${root.path}/pinned_documents']);
  });

  test(
    'stores metadata, file bytes, and thumbnail bytes, newest pinned first',
    () async {
      final older = PinnedDocument(
        documentId: 1,
        title: 'Passport',
        correspondent: 'City Hall',
        pinnedAt: DateTime.utc(2026, 11, 10),
      );
      final newer = PinnedDocument(
        documentId: 2,
        title: 'Health Insurance',
        pinnedAt: DateTime.utc(2026, 11, 20),
      );

      await store.save(
        older,
        fileBytes: Uint8List.fromList([1, 2, 3]),
        thumbnailBytes: Uint8List.fromList([9, 8]),
      );
      await store.save(newer, fileBytes: Uint8List.fromList([4, 5]));

      final entries = await store.readAll();
      expect(entries, [newer, older]);
      expect(await store.readFile(1), Uint8List.fromList([1, 2, 3]));
      expect(await store.readThumbnail(1), Uint8List.fromList([9, 8]));
      expect(await store.readFile(2), Uint8List.fromList([4, 5]));
      expect(await store.readThumbnail(2), isNull);
    },
  );

  test(
    'updating metadata preserves already stored file and thumbnail bytes',
    () async {
      final initial = PinnedDocument(
        documentId: 7,
        title: 'Old title',
        pinnedAt: DateTime.utc(2026, 11, 10),
      );
      await store.save(
        initial,
        fileBytes: Uint8List.fromList([10, 20]),
        thumbnailBytes: Uint8List.fromList([30, 40]),
      );

      final updated = PinnedDocument(
        documentId: 7,
        title: 'New title',
        correspondent: 'ACME',
        pinnedAt: initial.pinnedAt,
      );
      await store.save(updated);

      expect(await store.readAll(), [updated]);
      expect(await store.readFile(7), Uint8List.fromList([10, 20]));
      expect(await store.readThumbnail(7), Uint8List.fromList([30, 40]));
    },
  );

  test(
    'removes one pinned Document with its offline files, or clears all',
    () async {
      await store.save(
        PinnedDocument(
          documentId: 1,
          title: 'Passport',
          pinnedAt: DateTime.utc(2026, 11, 10),
        ),
        fileBytes: Uint8List.fromList([1, 2]),
        thumbnailBytes: Uint8List.fromList([3, 4]),
      );
      await store.save(
        PinnedDocument(
          documentId: 2,
          title: 'Contract',
          pinnedAt: DateTime.utc(2026, 11, 11),
        ),
        fileBytes: Uint8List.fromList([5, 6]),
      );

      await store.remove(1);
      await store.remove(999);

      expect((await store.readAll()).map((d) => d.documentId), [2]);
      expect(await store.readFile(1), isNull);
      expect(await store.readThumbnail(1), isNull);
      expect(await store.readFile(2), Uint8List.fromList([5, 6]));

      await store.clear();
      expect(await store.readAll(), isEmpty);
      expect(await store.readFile(2), isNull);
      await store.clear();
    },
  );
}
