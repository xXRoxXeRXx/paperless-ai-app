import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/upload/upload_library_store.dart';
import 'package:paperless_ai/core/upload/upload_queue_store.dart';
import 'package:paperless_ai/core/upload/upload_staging_store.dart';
import 'package:paperless_ai/features/upload/data/queued_upload.dart';
import 'package:paperless_ai/features/upload/data/upload_ids.dart';
import 'package:paperless_ai/features/upload/data/upload_item.dart';

import '../../../support/fake_upload_staging_store.dart';

const _origin = UploadOrigin(
  folderId: 'folder',
  folderName: 'Scans',
  sha256: 'hash',
);
const _current = UploadLibrary(id: 1, name: 'Current');
const _earlier = UploadLibrary(id: 2, name: 'Earlier');
const _staged = StagedUploadFile(
  path: 'staged/file',
  name: 'Scan.pdf',
  mimeType: 'application/pdf',
  length: 8,
);

void main() {
  final staging = FakeUploadStagingStore();
  final now = DateTime(2026, 12, 29);
  final before = DateTime(2026, 12, 1);

  QueuedUpload queued({UploadItem? old, UploadIds? ids}) => QueuedUpload(
    old: old,
    fileName: 'Scan.pdf',
    origin: _origin,
    now: now,
    newLibrary: _current,
    ids: ids ?? UploadIds(Random(1)),
  );

  UploadItem lost({
    UploadLibrary? library = _earlier,
    String? key = 'old-key',
  }) => UploadItem(
    id: 'old-id',
    fileName: 'Old.pdf',
    createdAt: before,
    origin: _origin,
    failedRuns: 2,
    library: library,
    phase: SendFailedPhase(
      keptKey: key,
      afterLostAnswer: true,
      afterServerError: true,
    ),
  );

  test('a new file starts with its own id and key and the current Library', () {
    final ids = UploadIds(Random(1));
    final first = queued(ids: ids);
    final second = queued(ids: ids);
    final item = first.waiting(_staged, staging);
    final phase = item.phase as WaitingPhase;

    expect(item.id, first.id);
    expect(item.id, isNot(second.id));
    expect(item.fileName, 'Scan.pdf');
    expect(item.createdAt, now);
    expect(item.origin, _origin);
    expect(item.library, _current);
    expect(item.failedRuns, 0);
    expect(phase.request.stagedPath, 'staged/file');
    expect(phase.request.idempotencyKey, isNotEmpty);
    expect(
      phase.request.idempotencyKey,
      isNot(second.waiting(_staged, staging).request!.idempotencyKey),
    );
    expect(phase.afterLostAnswer, isFalse);
    expect(phase.afterServerError, isFalse);
  });

  test('a file staged again keeps what its old item had', () {
    final item = queued(old: lost()).waiting(_staged, staging);
    final phase = item.phase as WaitingPhase;

    expect(item.id, 'old-id');
    expect(item.fileName, 'Scan.pdf');
    expect(item.createdAt, before);
    expect(item.library, _earlier);
    expect(item.failedRuns, 2);
    expect(phase.request.stagedPath, 'staged/file');
    expect(phase.request.idempotencyKey, 'old-key');
    expect(phase.afterLostAnswer, isTrue);
    expect(phase.afterServerError, isTrue);
  });

  test('a file staged again stays with the default Library', () {
    final item = queued(old: lost(library: null)).waiting(_staged, staging);

    expect(item.library, isNull);
  });

  test('a file staged again gets a key when its old item had none', () {
    final item = queued(old: lost(key: null)).waiting(_staged, staging);

    expect(item.request!.idempotencyKey, isNotEmpty);
  });

  test('a new file that cannot be staged has failed, without a key', () {
    final error = Exception('unreadable');
    final item = queued().notStaged(error);
    final phase = item.phase as SendFailedPhase;

    expect(item.library, _current);
    expect(phase.error, error);
    expect(phase.request, isNull);
    expect(phase.idempotencyKey, isNull);
  });

  test('a file that cannot be staged again keeps what its old item had', () {
    final item = queued(old: lost()).notStaged(Exception('unreadable'));
    final phase = item.phase as SendFailedPhase;

    expect(item.id, 'old-id');
    expect(item.createdAt, before);
    expect(item.library, _earlier);
    expect(item.failedRuns, 2);
    expect(phase.idempotencyKey, 'old-key');
    expect(phase.afterLostAnswer, isTrue);
    expect(phase.afterServerError, isTrue);
  });
}
