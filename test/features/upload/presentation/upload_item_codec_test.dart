import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/upload/upload_library_store.dart';
import 'package:paperless_ai/core/upload/upload_queue_store.dart';
import 'package:paperless_ai/features/upload/data/upload_repository.dart';
import 'package:paperless_ai/features/upload/presentation/upload_item.dart';
import 'package:paperless_ai/features/upload/presentation/upload_item_codec.dart';

import '../../../support/fake_upload_staging_store.dart';

/// Queue entries as earlier versions of the app stored them.
const _storedQueue = '''
[
  {"id":"w","fileName":"W.pdf","kind":"waiting","createdAtMs":1000,
   "stagedPath":"staged/w","mimeType":"application/pdf","fileLength":8,
   "idempotencyKey":"key-w"},
  {"id":"s","fileName":"S.pdf","kind":"sending","createdAtMs":1000,
   "stagedPath":"staged/s","mimeType":"application/pdf","fileLength":8,
   "idempotencyKey":"key-s"},
  {"id":"f","fileName":"F.pdf","kind":"failed","createdAtMs":1000,
   "stagedPath":"staged/f","mimeType":"application/pdf","fileLength":8,
   "idempotencyKey":"key-f","errorMessage":"Disk full",
   "afterLostAnswer":true},
  {"id":"p","fileName":"P.pdf","kind":"processing","createdAtMs":1000,
   "documentId":11},
  {"id":"u","fileName":"U.pdf","kind":"statusUnknown","createdAtMs":1000,
   "documentId":12},
  {"id":"st","fileName":"St.pdf","kind":"stored","createdAtMs":1000,
   "documentId":13},
  {"id":"pd","fileName":"Pd.pdf","kind":"processed","createdAtMs":1000,
   "documentId":14},
  {"id":"pf","fileName":"Pf.pdf","kind":"processingFailed","createdAtMs":1000,
   "documentId":15},
  {"id":"ps","fileName":"Ps.pdf","kind":"processingSkipped",
   "createdAtMs":1000,"documentId":16},
  {"id":"d","fileName":"D.pdf","kind":"duplicate","createdAtMs":1000,
   "documentId":17},
  {"id":"r","fileName":"R.pdf","kind":"rejected","createdAtMs":1000,
   "errorMessage":"Unsupported type"},
  {"id":"fw","fileName":"Fw.pdf","kind":"forwarded","createdAtMs":1000}
]
''';

void main() {
  late FakeUploadStagingStore staging;
  late Map<String, PersistedUploadItem> stored;

  setUp(() {
    staging = FakeUploadStagingStore();
    for (final id in ['w', 's', 'f']) {
      staging.files['staged/$id'] = Uint8List.fromList(
        utf8.encode('%PDF-1 $id'),
      );
    }
    stored = {
      for (final json in jsonDecode(_storedQueue) as List)
        (json as Map)['id'] as String: PersistedUploadItem.tryParse(json)!,
    };
  });

  UploadItem restore(String id, {bool stagedExists = true}) =>
      restoreUploadItem(
        stored[id]!,
        staging: staging,
        stagedExists: stagedExists,
      );

  test('reads every phase of a queue stored by earlier versions', () {
    final stages = {for (final id in stored.keys) id: restore(id).stage};

    expect(stages, {
      'w': UploadStage.waiting,
      's': UploadStage.waiting,
      'f': UploadStage.failed,
      'p': UploadStage.processing,
      'u': UploadStage.statusUnknown,
      'st': UploadStage.stored,
      'pd': UploadStage.processed,
      'pf': UploadStage.processingFailed,
      'ps': UploadStage.processingSkipped,
      'd': UploadStage.duplicate,
      'r': UploadStage.rejected,
      'fw': UploadStage.forwarded,
    });
    expect(restore('p').storedDocumentId, 11);
    expect(restore('d').openableDocumentId, 17);
  });

  test('a file interrupted while sending is sent again with its key, '
      'knowing the answer may have been lost', () {
    final phase = restore('s').phase as WaitingPhase;

    expect(phase.request.idempotencyKey, 'key-s');
    expect(phase.request.stagedPath, 'staged/s');
    expect(phase.afterLostAnswer, isTrue);
    expect((restore('w').phase as WaitingPhase).afterLostAnswer, isFalse);
  });

  test('a failed or waiting file keeps the server error across restarts', () {
    final json = (jsonDecode(_storedQueue) as List).cast<Map>();
    for (final id in ['f', 'w']) {
      final entry = PersistedUploadItem.tryParse({
        ...json.firstWhere((e) => e['id'] == id),
        'afterServerError': true,
      })!;
      final item = restoreUploadItem(
        entry,
        staging: staging,
        stagedExists: true,
      );
      final again = persistUploadItem(item);

      expect(again.afterServerError, isTrue, reason: id);
      expect(again.toJson()['afterServerError'], isTrue, reason: id);
      expect(persistUploadItem(restore(id)).afterServerError, isFalse);
    }
  });

  test('a failed file keeps its reason, its key and the lost answer', () {
    final item = restore('f');
    final phase = item.phase as SendFailedPhase;

    expect(phase.reason, 'Disk full');
    expect(phase.request?.idempotencyKey, 'key-f');
    expect(phase.afterLostAnswer, isTrue);
    expect(item.canRetry, isTrue);
  });

  test('a file to send whose staged copy is gone has failed for good', () {
    final item = restore('w', stagedExists: false);

    expect(item.stage, UploadStage.failed);
    expect(item.canRetry, isFalse);
  });

  test('every phase is stored again as earlier versions stored it', () {
    for (final id in stored.keys.where((id) => id != 's')) {
      expect(
        persistUploadItem(restore(id)).toJson(),
        stored[id]!.toJson(),
        reason: id,
      );
    }
  });

  group('items stored before ProcessingTarget', () {
    UploadPhase restoreJson(Map<String, Object?> json) => restoreUploadItem(
      PersistedUploadItem.tryParse(json)!,
      staging: staging,
      stagedExists: false,
    ).phase;

    test('follow the Document they name', () {
      final phase = restoreJson({
        'id': 'a',
        'fileName': 'A.pdf',
        'kind': 'processing',
        'createdAtMs': 1000,
        'documentId': 7,
      }) as ProcessingPhase;

      expect(phase.target, const DocumentTarget(7));
      expect(phase.documentId, 7);
      expect(phase.statusUnknown, isFalse);
    });

    test('follow the task they name', () {
      final phase = restoreJson({
        'id': 't',
        'fileName': 'T.pdf',
        'kind': 'statusUnknown',
        'createdAtMs': 1000,
        'taskId': 'uuid-1',
      }) as ProcessingPhase;

      expect(phase.target, const TaskTarget('uuid-1'));
      expect(phase.documentId, isNull);
      expect(phase.statusUnknown, isTrue);
    });

    test('are stored again in the same shape', () {
      final json = {
        'id': 'a',
        'fileName': 'A.pdf',
        'kind': 'processing',
        'createdAtMs': 1000,
        'documentId': 7,
      };
      final item = restoreUploadItem(
        PersistedUploadItem.tryParse(json)!,
        staging: staging,
        stagedExists: false,
      );

      expect(persistUploadItem(item).toJson(), json);
    });
  });

  group('a Paperless-ngx task', () {
    UploadItem item(UploadPhase phase) => UploadItem(
      id: 't',
      fileName: 'T.pdf',
      createdAt: DateTime.fromMillisecondsSinceEpoch(1000),
      phase: phase,
    );

    UploadItem roundTrip(UploadItem original) => restoreUploadItem(
      PersistedUploadItem.tryParse(
        jsonDecode(jsonEncode(persistUploadItem(original).toJson())),
      )!,
      staging: staging,
      stagedExists: false,
    );

    test('being followed keeps its task id', () {
      final stored = persistUploadItem(
        item(const ProcessingPhase(TaskTarget('uuid-1'))),
      );
      expect(stored.toJson(), {
        'id': 't',
        'fileName': 'T.pdf',
        'kind': 'processing',
        'createdAtMs': 1000,
        'taskId': 'uuid-1',
      });

      final phase =
          roundTrip(
                item(
                  const ProcessingPhase(TaskTarget('uuid-1'), checkFailures: 3),
                ),
              ).phase
              as ProcessingPhase;
      expect(phase.target, const TaskTarget('uuid-1'));
      expect(phase.documentId, isNull);
      expect(phase.statusUnknown, isTrue);
    });

    test('that ended without a Document keeps how it ended', () {
      for (final status in ProcessingStatus.values) {
        final restored = roundTrip(item(StoredPhase(null, status: status)));
        expect((restored.phase as StoredPhase).status, status);
        expect(restored.openableDocumentId, isNull);
      }
    });
  });

  test('a file from a Watched Folder keeps its origin', () {
    const origin = UploadOrigin(
      folderId: 'f1',
      folderName: 'Scans',
      sha256: 'abc123',
    );
    final item = UploadItem(
      id: 'o',
      fileName: 'O.pdf',
      createdAt: DateTime(2026, 12, 17),
      phase: const ForwardedPhase(),
      origin: origin,
    );

    final stored = PersistedUploadItem.tryParse(
      jsonDecode(jsonEncode(persistUploadItem(item).toJson())),
    )!;
    final restored = restoreUploadItem(
      stored,
      staging: FakeUploadStagingStore(),
      stagedExists: false,
    );

    expect(stored.origin, origin);
    expect(restored.origin, origin);
  });

  test('a queue stored before Watched Folders has no origin', () {
    final stored = PersistedUploadItem.tryParse({
      'id': 'x',
      'fileName': 'X.pdf',
      'kind': 'forwarded',
      'createdAtMs': 1000,
    })!;

    expect(stored.origin, isNull);
  });

  test('a file keeps its upload Library and whether it went to the default '
      'Library instead', () {
    const library = UploadLibrary(id: 2, name: 'Company');
    final item = UploadItem(
      id: 'l',
      fileName: 'L.pdf',
      createdAt: DateTime(2026, 12, 20),
      phase: const StoredPhase(21),
      library: library,
      sentToDefaultLibrary: true,
    );

    final stored = PersistedUploadItem.tryParse(
      jsonDecode(jsonEncode(persistUploadItem(item).toJson())),
    )!;
    final restored = restoreUploadItem(
      stored,
      staging: FakeUploadStagingStore(),
      stagedExists: false,
    );

    expect(stored.library, library);
    expect(stored.sentToDefaultLibrary, isTrue);
    expect(restored.library, library);
    expect(restored.sentToDefaultLibrary, isTrue);
    expect(stored.withFailedRuns(1).library, library);
  });

  test(
    'a queue stored before the upload Library goes to the default Library',
    () {
      final stored = PersistedUploadItem.tryParse({
        'id': 'x',
        'fileName': 'X.pdf',
        'kind': 'forwarded',
        'createdAtMs': 1000,
      })!;

      expect(stored.library, isNull);
      expect(stored.sentToDefaultLibrary, isFalse);
      expect(stored.toJson().containsKey('library'), isFalse);
    },
  );
}
