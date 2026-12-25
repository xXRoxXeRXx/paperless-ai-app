import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/clock/now.dart';
import 'package:paperless_ai/core/credentials/account.dart';
import 'package:paperless_ai/core/preferences/preference_store.dart';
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
    expect(prefs.values.containsKey('upload_queue'), isFalse);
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
    expect(prefs.values.containsKey('upload_queue'), isTrue);
  });

  test('dates legacy entries by nowProvider, in their stored order', () async {
    final prefs = FakePreferenceStore();
    await prefs.setString(
      UploadQueueStore.legacyPendingKey,
      jsonEncode([
        {'id': 99, 'name': 'First.pdf'},
        {'id': 100, 'name': 'Second.pdf'},
      ]),
    );
    final now = DateTime.utc(2026, 3, 4, 5, 6);
    final container = ProviderContainer(
      overrides: [
        preferenceStoreProvider.overrideWithValue(prefs),
        nowProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(container.dispose);

    final items = await container
        .read(uploadQueueStoreForAccountProvider(Account.legacyId))
        .read();

    expect(
      [for (final item in items) item.createdAtMs],
      [now.millisecondsSinceEpoch, now.millisecondsSinceEpoch - 1],
    );
  });

  test('ignores malformed JSON safely', () async {
    final prefs = FakePreferenceStore();
    await prefs.setString('upload_queue', '{not a list');
    final store = UploadQueueStore(prefs);
    expect(await store.read(), isEmpty);
  });

  test('merge leaves an item another writer changed since it was read as '
      'that writer stored it', () async {
    final store = UploadQueueStore(FakePreferenceStore());
    const read = PersistedUploadItem(
      id: 'a1',
      fileName: 'Invoice.pdf',
      kind: PersistedUploadKind.failed,
      createdAtMs: 1,
    );
    const sent = PersistedUploadItem(
      id: 'a1',
      fileName: 'Invoice.pdf',
      kind: PersistedUploadKind.stored,
      createdAtMs: 1,
      documentId: 7,
    );
    const retried = PersistedUploadItem(
      id: 'a1',
      fileName: 'Invoice.pdf',
      kind: PersistedUploadKind.waiting,
      createdAtMs: 1,
    );
    const added = PersistedUploadItem(
      id: 'b2',
      fileName: 'New.pdf',
      kind: PersistedUploadKind.waiting,
      createdAtMs: 2,
    );
    await store.merge(changed: [sent]);

    final merged = await store.merge(
      changed: [retried, added],
      basedOn: {'a1': read},
    );

    expect(merged, [sent, added]);
    expect(await store.merge(changed: [retried], basedOn: {'a1': sent}), [
      retried,
      added,
    ]);
  });
}
