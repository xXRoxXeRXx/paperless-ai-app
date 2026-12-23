import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/upload/upload_queue_store.dart';
import 'package:paperless_ai/features/upload/data/stored_queue_sync.dart';
import 'package:paperless_ai/features/upload/data/upload_item.dart';

import '../../../support/fake_preference_store.dart';
import '../../../support/fake_upload_staging_store.dart';

PersistedUploadItem _stored(
  String id, {
  PersistedUploadKind kind = PersistedUploadKind.stored,
  int documentId = 1,
  String? stagedPath,
}) => PersistedUploadItem(
  id: id,
  fileName: '$id.pdf',
  kind: kind,
  createdAtMs: 0,
  documentId: kind == PersistedUploadKind.stored ? documentId : null,
  stagedPath: stagedPath,
  idempotencyKey: stagedPath == null ? null : 'key-$id',
);

UploadItem _item(String id, {int documentId = 1}) => UploadItem(
  id: id,
  fileName: '$id.pdf',
  createdAt: DateTime.fromMillisecondsSinceEpoch(0),
  phase: StoredPhase(documentId),
);

/// Counts merges, fails them while [failure] is set, and holds reads and
/// merges back until [gate] completes.
class _Store extends UploadQueueStore {
  _Store() : super(FakePreferenceStore());

  int merges = 0;
  Object? failure;
  Completer<void>? gate;

  @override
  Future<List<PersistedUploadItem>> read() async {
    await gate?.future;
    return super.read();
  }

  @override
  Future<List<PersistedUploadItem>> merge({
    Iterable<PersistedUploadItem> changed = const [],
    Set<String> removed = const {},
    bool onlyStored = false,
    Map<String, PersistedUploadItem> basedOn = const {},
  }) async {
    merges++;
    if (failure case final failure?) throw failure;
    return super.merge(
      changed: changed,
      removed: removed,
      onlyStored: onlyStored,
      basedOn: basedOn,
    );
  }
}

void main() {
  late _Store store;
  late FakeUploadStagingStore staging;
  late List<UploadItem> items;
  late List<List<String>> taken;
  late List<Object> failures;
  late Set<String> sending;
  late bool current;
  late StoredQueueSync sync;

  setUp(() {
    store = _Store();
    staging = FakeUploadStagingStore();
    items = [];
    taken = [];
    failures = [];
    sending = {};
    current = true;
    sync = StoredQueueSync(
      store: store,
      staging: staging,
      isCurrent: () => current,
      items: () => items,
      isSending: (id) => sending.contains(id),
      onTaken: (changed) {
        taken.add([for (final item in changed) item.id]);
        final byId = {
          for (final item in items) item.id: item,
          for (final item in changed) item.id: item,
        };
        items = byId.values.toList();
      },
      onSaveFailed: failures.add,
    );
  });

  Future<Map<String, int?>> documentIds() async => {
    for (final item in await store.read()) item.id: item.documentId,
  };

  test('restores the stored queue, and takes each item in once', () async {
    await store.write([_stored('a'), _stored('b')]);

    await sync.restore();
    await sync.takeInStored();

    expect(taken, [
      ['a', 'b'],
    ]);
  });

  test(
    'a waiting file can be sent only while its staged copy exists',
    () async {
      staging.files['staged/kept'] = Uint8List(1);
      await store.write([
        _stored(
          'kept',
          kind: PersistedUploadKind.waiting,
          stagedPath: 'staged/kept',
        ),
        _stored(
          'gone',
          kind: PersistedUploadKind.waiting,
          stagedPath: 'staged/gone',
        ),
      ]);

      await sync.restore();

      expect(items.map((i) => i.stage), [
        UploadStage.waiting,
        UploadStage.failed,
      ]);
    },
  );

  test('takes in only what the background run changed', () async {
    await store.write([_stored('a'), _stored('b')]);
    await sync.restore();
    await store.merge(changed: [_stored('b', documentId: 2), _stored('c')]);

    await sync.takeInStored();

    expect(taken.last, ['b', 'c']);
    expect(items.map((i) => i.storedDocumentId), [1, 2, 1]);
  });

  test('does not take in an item the app is sending itself', () async {
    sending.add('a');
    await store.write([_stored('a'), _stored('b')]);

    await sync.takeInStored();

    expect(taken, [
      ['b'],
    ]);
  });

  test('saves its changes and removals beside those of the background '
      'run, which it takes in', () async {
    await store.write([_stored('a'), _stored('b')]);
    await sync.restore();
    await store.merge(changed: [_stored('background')]);
    items = [_item('a', documentId: 5), _item('new')];

    await sync.save();

    expect(await documentIds(), {'a': 5, 'background': 1, 'new': 1});
    expect(taken.last, ['background']);
  });

  test(
    'a change of the background run to the same item wins over its own',
    () async {
      await store.write([_stored('a')]);
      await sync.restore();
      await store.merge(changed: [_stored('a', documentId: 2)]);
      items = [_item('a', documentId: 3)];

      await sync.save();

      expect(await documentIds(), {'a': 2});
      expect(items.single.storedDocumentId, 2);
    },
  );

  test('writes nothing when nothing changed', () async {
    await store.write([_stored('a')]);
    await sync.restore();

    await sync.save();

    expect(store.merges, 0);
  });

  test('saving waits for the queue to be restored', () async {
    await store.write([_stored('a')]);
    final gate = store.gate = Completer<void>();
    final restored = sync.restore();
    items = [_item('new')];
    final saved = sync.save();
    await pumpEventQueue();
    expect(store.merges, 0);

    gate.complete();
    await restored;
    await saved;

    expect((await documentIds()).keys, unorderedEquals(['a', 'new']));
  });

  test('tells of a failed save and writes the change with the next', () async {
    items = [_item('a')];
    final failure = store.failure = StateError('storage full');

    await sync.save();
    expect(failures, [failure]);

    store.failure = null;
    await sync.save();
    expect(await documentIds(), {'a': 1});
    expect(failures, hasLength(1));
  });

  test('does nothing once the connection is no longer current', () async {
    await store.write([_stored('a')]);
    final gate = store.gate = Completer<void>();
    final restored = sync.restore();
    items = [_item('new')];
    final saved = sync.save();
    current = false;
    gate.complete();
    await restored;
    await saved;

    expect(taken, isEmpty);
    expect(store.merges, 0);
  });
}
