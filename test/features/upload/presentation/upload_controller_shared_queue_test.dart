import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/background/app_locks.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/account.dart';
import 'package:paperless_ai/core/upload/upload_queue_store.dart';
import 'package:paperless_ai/features/upload/presentation/upload_controller.dart';

import '../../../support/fake_background.dart';
import '../../../support/fake_credential_store.dart';
import '../../../support/fake_instance.dart';
import '../../../support/fake_preference_store.dart';
import '../../../support/fake_upload_staging_store.dart';
import '../../../support/test_container.dart';

UploadFile _pdf(String name) => UploadFile.fromBytes(
  Uint8List.fromList(utf8.encode('%PDF-1.4 $name')),
  name: name,
);

/// Waits until [done] holds, for at most five seconds.
Future<void> _eventually(Future<bool> Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!await done() && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

/// The app's upload queue and the background run of Watched Folders work
/// on the same saved queue.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeInstance instance;
  late FakePreferenceStore preferences;
  late FakeUploadStagingStore staging;
  late FakeQueueChangeSignal signal;
  late InProcessAppLocks locks;
  late ProviderContainer container;

  setUp(() async {
    instance = FakeInstance();
    preferences = FakePreferenceStore();
    staging = FakeUploadStagingStore();
    signal = FakeQueueChangeSignal();
    locks = InProcessAppLocks();
    container = testContainer(
      instance: instance,
      store: FakeCredentialStore(fakeInstanceCredentials),
      preferences: preferences,
      uploadStaging: staging,
      queueChanges: signal,
      locks: locks,
    );
    await container.read(connectionControllerProvider.future);
    await container.read(capabilitiesProvider.future);
  });

  UploadQueueStore store() => container.read(uploadQueueStoreProvider);
  List<UploadItem> items() => container.read(uploadControllerProvider).items;
  UploadController controller() =>
      container.read(uploadControllerProvider.notifier);

  /// Stages [name] and saves it as waiting, as the background run does,
  /// after [failedRuns] runs failed to send it.
  Future<void> queueInBackground(
    String id,
    String name, {
    int failedRuns = 0,
  }) async {
    final staged = await staging.stage(id, _pdf(name));
    await store().merge(
      changed: [
        PersistedUploadItem(
          id: id,
          fileName: name,
          kind: PersistedUploadKind.waiting,
          createdAtMs: 0,
          stagedPath: staged.path,
          mimeType: staged.mimeType,
          fileLength: staged.length,
          idempotencyKey: 'key-$id',
          origin: const UploadOrigin(
            folderId: 'scans',
            folderName: 'Scans',
            sha256: 'abc',
          ),
          failedRuns: failedRuns,
        ),
      ],
    );
  }

  test(
    'shows a file the background run queued once told, and sends it',
    () async {
      controller();
      await queueInBackground('bg', 'Background.pdf');

      signal.notify(Account.legacyId);
      await _eventually(
        () async =>
            items().singleOrNull?.stage == UploadStage.processing &&
            instance.uploads.length == 1,
      );

      expect(items().single.fileName, 'Background.pdf');
      expect(items().single.origin?.folderName, 'Scans');
      expect(instance.uploads.single.idempotencyKey, 'key-bg');
    },
  );

  test(
    'a file the app sends after failed runs starts its count over',
    () async {
      controller();
      await queueInBackground('bg', 'Background.pdf', failedRuns: 2);

      signal.notify(Account.legacyId);
      await _eventually(
        () async =>
            (await store().read()).singleOrNull?.kind ==
            PersistedUploadKind.processing,
      );

      expect(items().single.failedRuns, 0);
      expect((await store().read()).single.failedRuns, 0);
    },
  );

  test('a change for another Account is not taken in', () async {
    controller();
    await queueInBackground('bg', 'Background.pdf');

    signal.notify('someone-else');
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(items(), isEmpty);
  });

  test('does not send while the background run holds the send lock, and '
      'sends once told it is done', () async {
    final lease = await locks.tryHold(uploadSendLock(Account.legacyId));

    await controller().enqueue([_pdf('Chosen.pdf')]);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(instance.uploads, isEmpty);
    expect(items().single.stage, UploadStage.waiting);

    await lease!.release();
    signal.notify(Account.legacyId);
    await _eventually(
      () async => items().single.stage == UploadStage.processing,
    );
    expect(instance.uploads.single.fileName, 'Chosen.pdf');
  });

  test('saving its own changes keeps what the background run saved', () async {
    final lease = await locks.tryHold(uploadSendLock(Account.legacyId));
    controller();
    await queueInBackground('bg', 'Background.pdf');

    await controller().enqueue([_pdf('Chosen.pdf')]);
    await _eventually(() async => (await store().read()).length == 2);

    expect((await store().read()).map((i) => i.fileName).toSet(), {
      'Background.pdf',
      'Chosen.pdf',
    });
    await lease!.release();
  });

  test('removing a row saves only that removal', () async {
    instance.uploadOutcome = (_) => FakeUploadOutcome.rejected;
    await controller().enqueue([_pdf('Refused.pdf')]);
    await _eventually(
      () async => items().singleOrNull?.stage == UploadStage.rejected,
    );
    await queueInBackground('bg', 'Background.pdf');
    final lease = await locks.tryHold(uploadSendLock(Account.legacyId));

    await controller().remove(items().single.id);
    await _eventually(() async => (await store().read()).length == 1);

    expect((await store().read()).single.fileName, 'Background.pdf');
    await lease!.release();
  });

  test(
    'merge with onlyStored does not add back an item the user removed',
    () async {
      await store().merge(
        changed: [
          const PersistedUploadItem(
            id: 'gone',
            fileName: 'Gone.pdf',
            kind: PersistedUploadKind.stored,
            createdAtMs: 0,
          ),
        ],
        onlyStored: true,
      );

      expect(await store().read(), isEmpty);
    },
  );
}
