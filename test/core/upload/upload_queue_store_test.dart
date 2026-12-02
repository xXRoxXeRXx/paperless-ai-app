import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/upload/upload_queue_store.dart';

import '../../support/fake_preference_store.dart';

void main() {
  test('returns empty when nothing is stored', () async {
    final store = UploadQueueStore(FakePreferenceStore());
    expect(await store.read(), isEmpty);
  });

  test('round-trips queue items and clears when empty', () async {
    final prefs = FakePreferenceStore();
    final store = UploadQueueStore(prefs);
    const items = [
      PersistedUploadItem(
        id: 'a1',
        fileName: 'Invoice.pdf',
        kind: PersistedUploadKind.waiting,
        createdAtMs: 1000,
        stagedPath: '/support/upload_staging/a1',
        mimeType: 'application/pdf',
        fileLength: 123,
        idempotencyKey: 'key-1',
      ),
      PersistedUploadItem(
        id: 'b2',
        fileName: 'Receipt.jpg',
        kind: PersistedUploadKind.processed,
        createdAtMs: 2000,
        documentId: 42,
      ),
    ];

    await store.write(items);
    expect(await store.read(), items);

    await store.write(const []);
    expect(prefs.values.containsKey(UploadQueueStore.key), isFalse);
    expect(await store.read(), isEmpty);
  });

  test('migrates legacy pending_uploads entries on first read', () async {
    final prefs = FakePreferenceStore();
    await prefs.setString(
      UploadQueueStore.legacyPendingKey,
      jsonEncode([
        {'id': 99, 'name': 'Legacy.pdf'},
      ]),
    );
    final store = UploadQueueStore(prefs);

    final items = await store.read();

    expect(items, hasLength(1));
    expect(items.single.fileName, 'Legacy.pdf');
    expect(items.single.documentId, 99);
    expect(items.single.kind, PersistedUploadKind.processing);
    expect(
      prefs.values.containsKey(UploadQueueStore.legacyPendingKey),
      isFalse,
    );
    expect(prefs.values.containsKey(UploadQueueStore.key), isTrue);
  });

  test('ignores malformed JSON safely', () async {
    final prefs = FakePreferenceStore();
    await prefs.setString(UploadQueueStore.key, '{not a list');
    final store = UploadQueueStore(prefs);
    expect(await store.read(), isEmpty);
  });
}
