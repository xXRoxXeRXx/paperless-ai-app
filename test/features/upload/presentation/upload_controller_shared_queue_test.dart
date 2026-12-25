import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/account.dart';
import 'package:paperless_ai/core/upload/upload_queue_store.dart';
import 'package:paperless_ai/core/upload/watched_folder_store.dart';
import 'package:paperless_ai/features/upload/presentation/poll_schedule.dart';
import 'package:paperless_ai/features/upload/presentation/upload_controller.dart';
import 'package:paperless_ai/features/watched_folders/presentation/watched_folders_controller.dart';

import '../../../support/fake_app_locks.dart';
import '../../../support/fake_background.dart';
import '../../../support/fake_credential_store.dart';
import '../../../support/fake_instance.dart';
import '../../../support/fake_poll_schedule.dart';
import '../../../support/fake_preference_store.dart';
import '../../../support/fake_upload_staging_store.dart';
import '../../../support/fake_watched_folder_store.dart';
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
  late FakeAppLocks locks;
  late FakeDeviceState device;
  late FakeWatchedFolderStore watchedFolders;
  late FakePollSchedule networkCheck;
  late FakePollSchedule saveRetry;
  late ProviderContainer container;

  setUp(() async {
    instance = FakeInstance();
    preferences = FakePreferenceStore();
    staging = FakeUploadStagingStore();
    signal = FakeQueueChangeSignal();
    locks = FakeAppLocks();
    saveRetry = FakePollSchedule();
    device = FakeDeviceState();
    watchedFolders = FakeWatchedFolderStore();
    networkCheck = FakePollSchedule();
    container = testContainer(
      instance: instance,
      store: FakeCredentialStore(fakeInstanceCredentials),
      preferences: preferences,
      uploadStaging: staging,
      queueChanges: signal,
      locks: locks,
      device: device,
      watchedFolders: watchedFolders,
      overrides: [
        networkCheckScheduleProvider.overrideWithValue(networkCheck.create),
        saveRetryScheduleProvider.overrideWithValue(saveRetry.create),
      ],
    );
    await container.read(connectionControllerProvider.future);
    await container.read(capabilitiesProvider.future);
  });

  UploadQueueStore store() => container.read(uploadQueueStoreProvider);
  List<UploadItem> items() => container.read(uploadControllerProvider).items;
  UploadController controller() =>
      container.read(uploadControllerProvider.notifier);

  /// Stages [name] and saves it as waiting, as the background run does,
  /// after [failedRuns] runs failed to send it; as failed with [kind].
  Future<void> queueInBackground(
    String id,
    String name, {
    int failedRuns = 0,
    PersistedUploadKind kind = PersistedUploadKind.waiting,
    String folderId = 'scans',
  }) async {
    final staged = await staging.stage(id, _pdf(name));
    await store().merge(
      changed: [
        PersistedUploadItem(
          id: id,
          fileName: name,
          kind: kind,
          createdAtMs: 0,
          stagedPath: staged.path,
          mimeType: staged.mimeType,
          fileLength: staged.length,
          idempotencyKey: 'key-$id',
          origin: UploadOrigin(
            folderId: folderId,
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

  /// Saves the item [id] as stored on the Instance, as the background run
  /// does once it sent it.
  Future<void> sentInBackground(String id) async {
    final sent = (await store().read()).singleWhere((i) => i.id == id);
    await store().merge(
      changed: [
        PersistedUploadItem(
          id: sent.id,
          fileName: sent.fileName,
          kind: PersistedUploadKind.stored,
          createdAtMs: sent.createdAtMs,
          documentId: 41,
          origin: sent.origin,
        ),
      ],
    );
  }

  test('sends nothing the background run sent just before it gave up the '
      'send lock, even before the app was told', () async {
    final lease = await locks.tryHold(uploadSendLock(Account.legacyId));
    await controller().enqueue([_pdf('Chosen.pdf')]);
    await _eventually(() async => (await store().read()).length == 1);
    await sentInBackground(items().single.id);
    await lease!.release();

    // Sending starts before the app takes in what the background run told.
    await controller().enqueue([_pdf('Other.pdf')]);
    await _eventually(() async => items().every((i) => i.reachedInstance));

    expect(instance.uploads.map((u) => u.fileName), ['Other.pdf']);
    expect(
      items().singleWhere((i) => i.fileName == 'Chosen.pdf').reachedInstance,
      isTrue,
    );
  });

  test('a change the app saves keeps what the background run saved of the '
      'same file meanwhile', () async {
    final lease = await locks.tryHold(uploadSendLock(Account.legacyId));
    controller();
    await queueInBackground(
      'bg',
      'Background.pdf',
      kind: PersistedUploadKind.failed,
    );
    signal.notify(Account.legacyId);
    await _eventually(() async => items().singleOrNull?.canRetry ?? false);
    // The background run sends it again before the app was told.
    await sentInBackground('bg');
    await lease!.release();

    await controller().retry('bg');
    await _eventually(() async => items().single.reachedInstance);

    expect(instance.uploads, isEmpty);
    expect((await store().read()).single.kind, PersistedUploadKind.stored);
  });

  test('counts a file the background run queued as queued before the app '
      'took it in', () async {
    controller();
    await queueInBackground('bg', 'Background.pdf');

    expect(await controller().queuedWatchedHashes(), {'abc'});
  });

  test('counts a file the background run sends just while the app looks as '
      'queued', () async {
    final lease = await locks.tryHold(uploadSendLock(Account.legacyId));
    controller();
    await queueInBackground(
      'bg',
      'Background.pdf',
      kind: PersistedUploadKind.failed,
    );
    signal.notify(Account.legacyId);
    await _eventually(() async => items().singleOrNull?.canRetry ?? false);
    // The background run is sending it; the app was not told.
    await queueInBackground(
      'bg',
      'Background.pdf',
      kind: PersistedUploadKind.sending,
    );
    // It ends after the app read the queue, before the app looks for the copy.
    var asked = 0;
    staging.beforeExists = (path) async {
      if (++asked < 2) return;
      staging.beforeExists = null;
      await sentInBackground('bg');
      await staging.delete(path);
    };

    expect(await controller().queuedWatchedHashes(), {'abc'});
    expect(asked, 2);
    await lease!.release();
  });

  for (final (action, failedFirst) in [('cancel', false), ('remove', true)]) {
    test('a file from a Watched Folder the user took out with $action is not '
        'uploaded from one again', () async {
      final lease = await locks.tryHold(uploadSendLock(Account.legacyId));
      controller();
      await queueInBackground(
        'bg',
        'Background.pdf',
        kind: failedFirst
            ? PersistedUploadKind.failed
            : PersistedUploadKind.waiting,
      );
      signal.notify(Account.legacyId);
      await _eventually(() async => items().length == 1);

      if (failedFirst) {
        await controller().remove('bg');
      } else {
        await controller().cancel('bg');
      }

      expect(items(), isEmpty);
      expect(await store().read(), isEmpty);
      final folders = container.read(watchedFolderStoreProvider);
      expect((await folders.read()).uploaded, {'abc'});
      await lease!.release();
    });
  }

  group('while the device storage is full', () {
    setUp(() => locks.full = true);

    void free() {
      locks.full = false;
      watchedFolders.updateError = null;
    }

    for (final onResume in [false, true]) {
      test('the queue is saved once there is space again '
          '(on resume: $onResume)', () async {
        await controller().enqueue([_pdf('Letter.pdf')]);
        await _eventually(() async => saveRetry.isScheduled);
        expect(await store().read(), isEmpty);

        free();
        onResume ? saveRetry.resume() : saveRetry.due();
        await _eventually(() async => (await store().read()).isNotEmpty);

        expect((await store().read()).single.fileName, 'Letter.pdf');
      });
    }

    test('saving is tried again for as long as it fails', () async {
      await controller().enqueue([_pdf('Letter.pdf')]);
      await _eventually(() async => saveRetry.isScheduled);

      saveRetry.due();
      await _eventually(() async => saveRetry.isScheduled);

      expect(saveRetry.isScheduled, isTrue);
    });

    test('a file from a Watched Folder the user took out is not queued '
        'again, and enters the upload record once there is space', () async {
      locks.full = false;
      final lease = await locks.tryHold(uploadSendLock(Account.legacyId));
      controller();
      await queueInBackground('bg', 'Background.pdf');
      signal.notify(Account.legacyId);
      await _eventually(() async => items().length == 1);
      locks.full = true;
      watchedFolders.updateError = lockUnavailable;

      await controller().cancel('bg');

      expect(watchedFolders.state.uploaded, isEmpty);
      expect(await controller().queuedWatchedHashes(), {'abc'});
      expect(saveRetry.isScheduled, isTrue);

      free();
      saveRetry.due();
      await _eventually(() async => (await store().read()).isEmpty);

      expect(watchedFolders.state.uploaded, {'abc'});
      expect(await store().read(), isEmpty);
      expect(await controller().queuedWatchedHashes(), isEmpty);
      await lease!.release();
    });
  });

  group('on a metered network', () {
    setUp(() async {
      device.metered = true;
      await watchedFolders.update(
        (state) => state.copyWith(
          folders: [
            WatchedFolder(id: 'scans', uri: 'content://scans', name: 'Scans'),
            WatchedFolder(
              id: 'phone',
              uri: 'content://phone',
              name: 'Phone',
              allowMetered: true,
            ),
          ],
        ),
      );
    });

    Iterable<String> sent() => instance.uploads.map((u) => u.fileName);
    UploadItem named(String name) =>
        items().singleWhere((i) => i.fileName == name);

    /// Opens the app with [name] of the Wi-Fi-only folder left in the queue.
    Future<void> openWithHeld(String name) async {
      await queueInBackground('wifi', name);
      controller();
      await _eventually(() async => networkCheck.isScheduled);
    }

    test('holds the files of a Wi-Fi-only folder, and sends those of a '
        'folder that may use mobile data and those the user chose', () async {
      await queueInBackground('wifi', 'Wifi.pdf');
      await queueInBackground('mobile', 'Mobile.pdf', folderId: 'phone');
      await controller().enqueue([_pdf('Chosen.pdf')]);
      await _eventually(
        () async =>
            named('Mobile.pdf').reachedInstance &&
            named('Chosen.pdf').reachedInstance,
      );

      expect(sent(), unorderedEquals(['Mobile.pdf', 'Chosen.pdf']));
      expect(named('Wifi.pdf').stage, UploadStage.waiting);
      expect(container.read(uploadControllerProvider).heldForUnmetered, {
        'wifi',
      });
    });

    test('sends the files left of a removed folder that could use mobile '
        'data, and holds those of a removed Wi-Fi-only one', () async {
      final folders = container.read(watchedFoldersProvider.notifier);
      await folders.remove('phone');
      await folders.remove('scans');
      await queueInBackground('mobile', 'Mobile.pdf', folderId: 'phone');
      await queueInBackground('wifi', 'Wifi.pdf');
      signal.notify(Account.legacyId);
      await _eventually(
        () async =>
            networkCheck.isScheduled && named('Mobile.pdf').reachedInstance,
      );

      expect(watchedFolders.state.folders, isEmpty);
      expect(sent(), ['Mobile.pdf']);
      expect(named('Wifi.pdf').stage, UploadStage.waiting);
    });

    test('sends the files left of a removed Wi-Fi-only folder once it is '
        'added again and may use mobile data', () async {
      await openWithHeld('Wifi.pdf');
      final folders = container.read(watchedFoldersProvider.notifier);
      await folders.remove('scans');
      await watchedFolders.update(
        (state) => state.copyWith(
          folders: [
            ...state.folders,
            const WatchedFolder(
              id: 'scans-again',
              uri: 'content://scans',
              name: 'Scans',
            ),
          ],
        ),
      );

      await folders.setAllowMetered('scans-again', allow: true);
      await _eventually(() async => items().single.reachedInstance);

      expect(sent(), ['Wifi.pdf']);
    });

    test('sends held files once the network is unmetered', () async {
      await openWithHeld('Wifi.pdf');

      // Still metered: held on, and checked again.
      networkCheck.due();
      await _eventually(() async => networkCheck.isScheduled);
      expect(sent(), isEmpty);

      device.metered = false;
      networkCheck.due();
      await _eventually(() async => items().single.reachedInstance);

      expect(sent(), ['Wifi.pdf']);
      expect(
        container.read(uploadControllerProvider).heldForUnmetered,
        isEmpty,
      );
      expect(networkCheck.isScheduled, isFalse);
    });

    test('looks again when asked to send while the network is being '
        'checked', () async {
      await openWithHeld('Wifi.pdf');
      final hold = device.holdMetered = Completer<void>();
      networkCheck.due();

      // The check under way still answers "metered".
      device.metered = false;
      await controller().sendAllowed();
      device.holdMetered = null;
      hold.complete();
      await _eventually(() async => items().single.reachedInstance);

      expect(sent(), ['Wifi.pdf']);
    });

    test('leaves the send lock free while it holds every file', () async {
      await openWithHeld('Wifi.pdf');

      final lease = await locks.tryHold(uploadSendLock(Account.legacyId));

      expect(lease, isNotNull);
      await lease!.release();
    });

    test('sends held files once their folder may use mobile data', () async {
      await openWithHeld('Wifi.pdf');

      await container
          .read(watchedFoldersProvider.notifier)
          .setAllowMetered('scans', allow: true);
      await _eventually(() async => items().single.reachedInstance);

      expect(sent(), ['Wifi.pdf']);
    });

    test(
      'trying a failed file of a Wi-Fi-only folder again holds it',
      () async {
        await queueInBackground(
          'wifi',
          'Wifi.pdf',
          kind: PersistedUploadKind.failed,
        );
        controller();
        await _eventually(() async => items().isNotEmpty);

        await controller().retry('wifi');

        expect(sent(), isEmpty);
        expect(items().single.stage, UploadStage.waiting);
      },
    );
  });
}
