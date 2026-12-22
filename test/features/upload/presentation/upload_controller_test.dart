import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/logging/app_log.dart';
import 'package:paperless_ai/core/upload/upload_queue_store.dart';
import 'package:paperless_ai/features/documents/presentation/document_invalidation.dart';
import 'package:paperless_ai/features/upload/presentation/poll_schedule.dart';
import 'package:paperless_ai/features/upload/presentation/upload_controller.dart';
import 'package:paperless_ai/features/upload/presentation/upload_ids.dart';

import '../../../support/fake_app_log_store.dart';
import '../../../support/fake_credential_store.dart';
import '../../../support/fake_instance.dart';
import '../../../support/fake_poll_schedule.dart';
import '../../../support/fake_preference_store.dart';
import '../../../support/fake_upload_staging_store.dart';
import '../../../support/test_container.dart';

UploadFile _pdf(String name) => UploadFile.fromBytes(
  Uint8List.fromList(utf8.encode('%PDF-1.4 $name')),
  name: name,
);

/// Waits until [done] holds, checking every few milliseconds, for at most
/// five seconds; the expectations after it report what is still missing.
Future<void> _eventually(Future<bool> Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!await done() && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final credentials = Credentials(
    url: InstanceUrl.parse(FakeInstance.baseUrl),
    apiKey: FakeInstance.validKey,
  );

  Future<ProviderContainer> connectedContainer({
    FakeInstance? instance,
    FakePreferenceStore? preferences,
    FakeUploadStagingStore? staging,
    FakeAppLogStore? logs,
    List<Override> overrides = const [],
  }) async {
    final container = testContainer(
      instance: instance,
      store: FakeCredentialStore(credentials),
      preferences: preferences,
      uploadStaging: staging,
      logs: logs,
      overrides: overrides,
    );
    await container.read(connectionControllerProvider.future);
    await container.read(capabilitiesProvider.future);
    return container;
  }

  test('stages, uploads sequentially, deletes staged file on success, and '
      'persists lightweight history', () async {
    final instance = FakeInstance();
    final preferences = FakePreferenceStore();
    final staging = FakeUploadStagingStore();
    final container = await connectedContainer(
      instance: instance,
      preferences: preferences,
      staging: staging,
    );

    final controller = container.read(uploadControllerProvider.notifier);
    await controller.enqueue([_pdf('One.pdf'), _pdf('Two.pdf')]);
    // Wait for the queue to drain and persist, however long the machine
    // takes under load.
    await _eventually(() async {
      final items = container.read(uploadControllerProvider).items;
      final persisted = await UploadQueueStore(preferences).read();
      return items.length == 2 &&
          items.every((i) => i.stage == UploadStage.processing) &&
          staging.files.isEmpty &&
          persisted.length == 2 &&
          persisted.every((p) => p.kind == PersistedUploadKind.processing);
    });

    final state = container.read(uploadControllerProvider);
    expect(state.items.map((i) => i.fileName), ['One.pdf', 'Two.pdf']);
    expect(state.items.every((i) => i.stage == UploadStage.processing), isTrue);
    expect(staging.files, isEmpty, reason: 'staged files deleted after upload');

    final persisted = await UploadQueueStore(preferences).read();
    expect(persisted, hasLength(2));
    expect(
      persisted.every((p) => p.kind == PersistedUploadKind.processing),
      isTrue,
    );
    expect(persisted.every((p) => p.stagedPath == null), isTrue);
  });

  test(
    'keeps staged file on failure, preserves afterLostAnswer across '
    'restart, and promotes lost-answer duplicate to stored on retry',
    () async {
      final instance = FakeInstance()..loseNextUploadAnswer = true;
      final preferences = FakePreferenceStore();
      final staging = FakeUploadStagingStore();
      final container = await connectedContainer(
        instance: instance,
        preferences: preferences,
        staging: staging,
      );

      final controller = container.read(uploadControllerProvider.notifier);
      await controller.enqueue([_pdf('Lost.pdf')]);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      var item = container.read(uploadControllerProvider).items.single;
      expect(item.stage, UploadStage.failed);
      expect((item.phase as SendFailedPhase).afterLostAnswer, isTrue);
      expect(staging.files, hasLength(1), reason: 'staged file kept for retry');

      // Simulate an app restart before the user taps Retry.
      final restarted = await connectedContainer(
        instance: instance,
        preferences: preferences,
        staging: staging,
      );
      restarted.read(uploadControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      item = restarted.read(uploadControllerProvider).items.single;
      expect(item.stage, UploadStage.failed);
      expect((item.phase as SendFailedPhase).afterLostAnswer, isTrue);

      await restarted.read(uploadControllerProvider.notifier).retry(item.id);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      item = restarted.read(uploadControllerProvider).items.single;
      expect(item.stage, UploadStage.processing);
      expect(item.storedDocumentId, isNotNull);
      expect(staging.files, isEmpty);
      expect(
        instance.uploads.map((u) => u.idempotencyKey).toSet(),
        hasLength(1),
      );
    },
  );

  test('restores interrupted sending item as waiting with afterLostAnswer and '
      'auto-resumes on startup', () async {
    final instance = FakeInstance();
    final preferences = FakePreferenceStore();
    final staging = FakeUploadStagingStore();
    final staged = await staging.stage('u1', _pdf('Resume.pdf'));
    await UploadQueueStore(preferences).write([
      PersistedUploadItem(
        id: 'u1',
        fileName: 'Resume.pdf',
        kind: PersistedUploadKind.sending,
        createdAtMs: 1000,
        stagedPath: staged.path,
        mimeType: staged.mimeType,
        fileLength: staged.length,
        idempotencyKey: 'key-resume',
      ),
    ]);

    final container = await connectedContainer(
      instance: instance,
      preferences: preferences,
      staging: staging,
    );
    container.read(uploadControllerProvider);
    await Future<void>.delayed(const Duration(milliseconds: 80));

    expect(instance.uploads.single.idempotencyKey, 'key-resume');
    final item = container.read(uploadControllerProvider).items.single;
    expect(item.stage, UploadStage.processing);
    expect(staging.files, isEmpty);
  });

  test(
    'does not auto-retry failed items on restart, but manual retry works',
    () async {
      final instance = FakeInstance();
      final preferences = FakePreferenceStore();
      final staging = FakeUploadStagingStore();
      final staged = await staging.stage('u1', _pdf('Failed.pdf'));
      await UploadQueueStore(preferences).write([
        PersistedUploadItem(
          id: 'u1',
          fileName: 'Failed.pdf',
          kind: PersistedUploadKind.failed,
          createdAtMs: 1000,
          stagedPath: staged.path,
          mimeType: staged.mimeType,
          fileLength: staged.length,
          idempotencyKey: 'key-failed',
        ),
      ]);

      final container = await connectedContainer(
        instance: instance,
        preferences: preferences,
        staging: staging,
      );
      container.read(uploadControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(instance.uploads, isEmpty);
      final item = container.read(uploadControllerProvider).items.single;
      expect(item.stage, UploadStage.failed);
      expect(item.canRetry, isTrue);

      await container.read(uploadControllerProvider.notifier).retry(item.id);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(instance.uploads.single.idempotencyKey, 'key-failed');
      expect(
        container.read(uploadControllerProvider).items.single.stage,
        UploadStage.processing,
      );
    },
  );

  test('cancel removes waiting item and deletes its staged file', () async {
    final instance = FakeInstance();
    final staging = FakeUploadStagingStore();
    final gate = Completer<void>();
    instance.uploadGate = gate;
    final container = await connectedContainer(
      instance: instance,
      staging: staging,
    );

    final controller = container.read(uploadControllerProvider.notifier);
    await controller.enqueue([_pdf('First.pdf'), _pdf('Second.pdf')]);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    final items = container.read(uploadControllerProvider).items;
    expect(items[0].stage, UploadStage.sending);
    expect(items[1].stage, UploadStage.waiting);

    await controller.cancel(items[1].id);
    expect(
      container.read(uploadControllerProvider).items.map((i) => i.fileName),
      ['First.pdf'],
    );
    expect(staging.files, hasLength(1));

    gate.complete();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(instance.uploads.map((u) => u.fileName), ['First.pdf']);
    expect(staging.files, isEmpty);
  });

  test('retryAllFailed retries all failed items and clearCompleted removes '
      'only completed items', () async {
    final instance = FakeInstance()
      ..uploadOutcome = (_) => FakeUploadOutcome.failed;
    final container = await connectedContainer(instance: instance);
    final controller = container.read(uploadControllerProvider.notifier);

    await controller.enqueue([_pdf('A.pdf'), _pdf('B.pdf')]);
    await _eventually(
      () async =>
          container.read(uploadControllerProvider).retryableFailedCount == 2,
    );

    expect(container.read(uploadControllerProvider).retryableFailedCount, 2);
    expect(container.read(uploadControllerProvider).hasError, isTrue);

    instance.uploadOutcome = (_) => FakeUploadOutcome.stored;
    instance.archiveMode = FakeArchiveMode.paperless;
    await controller.retryAllFailed();
    await _eventually(
      () async => container.read(uploadControllerProvider).badgeCount == 0,
    );

    final afterRetry = container.read(uploadControllerProvider);
    expect(afterRetry.badgeCount, 0);
    expect(afterRetry.completedItems, hasLength(2));

    await controller.clearCompleted();
    expect(container.read(uploadControllerProvider).items, isEmpty);
  });

  test('caps completed history at 50 items', () async {
    final instance = FakeInstance()..archiveMode = FakeArchiveMode.paperless;
    final container = await connectedContainer(instance: instance);
    final controller = container.read(uploadControllerProvider.notifier);

    await controller.enqueue([for (var i = 0; i < 55; i++) _pdf('Doc$i.pdf')]);
    for (
      var i = 0;
      i < 50 && container.read(uploadControllerProvider).badgeCount > 0;
      i++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }

    expect(
      container.read(uploadControllerProvider).completedItems,
      hasLength(UploadController.maxCompletedHistory),
    );
  });

  test('logs a warning when persisting the upload queue fails', () async {
    final logs = FakeAppLogStore();
    final container = await connectedContainer(
      logs: logs,
      overrides: [
        uploadQueueStoreProvider.overrideWithValue(_FailingUploadQueueStore()),
      ],
    );

    await container.read(uploadControllerProvider.notifier).enqueue([
      _pdf('Report.pdf'),
    ]);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final entries = await logs.readAll();
    expect(
      entries.any(
        (e) =>
            e.level == AppLogLevel.warning &&
            e.tag == 'upload' &&
            e.message == 'Failed to persist upload queue',
      ),
      isTrue,
    );
  });
  test('logs a staging failure without the file path', () async {
    final logs = FakeAppLogStore();
    final staging = FakeUploadStagingStore()
      ..failNextStage = const FileSystemException(
        'Cannot copy file',
        '/data/user/0/app/cache/Secret Invoice.pdf',
        OSError('No space left on device', 28),
      );
    final container = await connectedContainer(logs: logs, staging: staging);

    await container.read(uploadControllerProvider.notifier).enqueue([
      _pdf('Secret Invoice.pdf'),
    ]);
    await pumpEventQueue();

    final entry = (await logs.readAll()).singleWhere(
      (e) => e.message == 'Failed to stage upload file',
    );
    expect(entry.detail, 'FileSystemException (OS error 28)');
  });

  test(
    'new files get their ids and idempotency keys from uploadIdsProvider',
    () async {
      final instance = FakeInstance()..archiveMode = FakeArchiveMode.paperless;
      final container = await connectedContainer(
        instance: instance,
        overrides: [uploadIdsProvider.overrideWithValue(_CountingUploadIds())],
      );

      await container.read(uploadControllerProvider.notifier).enqueue([
        _pdf('A.pdf'),
        _pdf('B.pdf'),
      ]);
      await pumpEventQueue();

      expect(container.read(uploadControllerProvider).items.map((i) => i.id), [
        'item-1',
        'item-2',
      ]);
      expect(instance.uploads.map((u) => u.idempotencyKey), ['key-1', 'key-2']);
    },
  );

  test('the Document views are refreshed when an upload is stored and '
      'again when its processing ends', () async {
    final instance = FakeInstance();
    final schedule = FakePollSchedule();
    var added = 0;
    final container = await connectedContainer(
      instance: instance,
      overrides: [
        pollScheduleProvider.overrideWithValue(schedule.create),
        documentInvalidationProvider.overrideWith(
          (ref) => _RecordingInvalidation(ref, onAdded: () => added++),
        ),
      ],
    );

    await container.read(uploadControllerProvider.notifier).enqueue([
      _pdf('Scan.pdf'),
    ]);
    await pumpEventQueue();
    final item = container.read(uploadControllerProvider).items.single;
    expect(item.stage, UploadStage.processing);
    expect(added, 1);

    // A check while still processing changes nothing on the Instance.
    schedule.due();
    await pumpEventQueue();
    expect(added, 1);

    instance.setStatus(item.storedDocumentId!, 'processed');
    schedule.due();
    await pumpEventQueue();
    expect(
      container.read(uploadControllerProvider).items.single.stage,
      UploadStage.processed,
    );
    expect(added, 2);
  });

  group('following the Processing Status', () {
    late FakeInstance instance;
    late FakePollSchedule schedule;
    late ProviderContainer container;

    setUp(() async {
      instance = FakeInstance();
      schedule = FakePollSchedule();
      container = await connectedContainer(
        instance: instance,
        overrides: [pollScheduleProvider.overrideWithValue(schedule.create)],
      );
      await container.read(uploadControllerProvider.notifier).enqueue([
        _pdf('Scan.pdf'),
      ]);
      await pumpEventQueue();
    });

    UploadItem item() => container.read(uploadControllerProvider).items.single;

    test('checks again on schedule until processing ends', () async {
      expect(item().stage, UploadStage.processing);
      expect(schedule.delays, [UploadController.pollInterval]);

      schedule.due();
      await pumpEventQueue();
      expect(schedule.delays, hasLength(2));

      instance.setStatus(item().storedDocumentId!, 'processed');
      schedule.due();
      await pumpEventQueue();

      expect(item().stage, UploadStage.processed);
      expect(schedule.isScheduled, isFalse);
    });

    test(
      'waits twice as long after each failed check, then gives up',
      () async {
        instance.failRequest = (request) =>
            request.method == 'GET' &&
                RegExp(r'^/api/documents/\d+$').hasMatch(request.uri.path)
            ? 500
            : null;

        for (var i = 0; i < UploadItem.maxCheckFailures; i++) {
          schedule.due();
          await pumpEventQueue();
        }

        expect(schedule.delays, [
          UploadController.pollInterval,
          UploadController.pollInterval * 2,
          UploadController.pollInterval * 4,
        ]);
        expect(item().stage, UploadStage.statusUnknown);
        expect(schedule.isScheduled, isFalse);
      },
    );

    test('pauses in the background and checks on return', () async {
      schedule.hide();
      instance.setStatus(item().storedDocumentId!, 'processed');
      expect(schedule.isScheduled, isFalse);

      schedule.resume();
      await pumpEventQueue();

      expect(item().stage, UploadStage.processed);
    });
  });
}

class _CountingUploadIds implements UploadIds {
  var _items = 0;
  var _keys = 0;

  @override
  String newItemId() => 'item-${++_items}';

  @override
  String newIdempotencyKey() => 'key-${++_keys}';
}

class _FailingUploadQueueStore implements UploadQueueStore {
  @override
  String get key => 'upload_queue';

  @override
  Future<List<PersistedUploadItem>> read() async => const [];

  @override
  Future<void> write(List<PersistedUploadItem> items) async {
    throw StateError('storage full');
  }

  @override
  Future<List<PersistedUploadItem>> merge({
    Iterable<PersistedUploadItem> changed = const [],
    Set<String> removed = const {},
    bool onlyStored = false,
    Map<String, PersistedUploadItem> basedOn = const {},
  }) async {
    throw StateError('storage full');
  }

  @override
  Future<void> clear() async {}
}

/// Counts the Documents reported as added.
class _RecordingInvalidation extends DocumentInvalidation {
  _RecordingInvalidation(super.ref, {required this.onAdded});

  final void Function() onAdded;

  @override
  void documentsAdded() => onAdded();
}
