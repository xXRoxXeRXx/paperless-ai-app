import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/clock/now.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/preferences/preference_store.dart';
import 'package:paperless_ai/core/upload/account_data_guard.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/upload/upload_library_store.dart';
import 'package:paperless_ai/core/upload/upload_queue_store.dart';
import 'package:paperless_ai/core/upload/watched_folder_store.dart';
import 'package:paperless_ai/features/upload/data/upload_queue_sender.dart';
import 'package:paperless_ai/features/upload/data/upload_repository.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/features/watched_folders/background/watched_folder_run.dart';
import 'package:paperless_ai/l10n/generated/app_localizations.dart';
import 'package:paperless_ai/l10n/generated/app_localizations_en.dart';

import '../../support/fake_account_stores.dart';
import '../../support/fake_app_lock.dart';
import '../../support/fake_app_locks.dart';
import '../../support/fake_background.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_folder_access.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_local_notifications.dart';
import '../../support/test_container.dart';

String _sha(String content) => sha256.convert(utf8.encode(content)).toString();

const _otherKey = 'pai_ffff0000_0therS3cret0therS3cret0';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final AppLocalizations l10n = AppLocalizationsEn();
  final anna = Account(id: 'anna', credentials: fakeInstanceCredentials);
  final ben = Account(
    id: 'ben',
    credentials: Credentials(
      url: InstanceUrl.parse(FakeInstance.baseUrl),
      apiKey: _otherKey,
    ),
  );

  late FakeFolderAccess device;
  late FakeAccountStores stores;
  late FakeInstance instance;
  late FakeLocalNotifications notifications;
  late FakeDeviceState deviceState;
  late FakeQueueChangeSignal signal;
  late FakeAppLocks locks;
  late FakeClock clock;
  late FakeCredentialStore credentials;
  late FakeBackgroundScheduler scheduler;
  late ProviderContainer container;
  late List<Duration> waits;
  late void Function() onWait;

  setUp(() {
    device = FakeFolderAccess();
    stores = FakeAccountStores();
    instance = FakeInstance(
      keys: {
        FakeInstance.validKey: const FakeApiKey(),
        _otherKey: const FakeApiKey(),
      },
    );
    notifications = FakeLocalNotifications();
    deviceState = FakeDeviceState();
    signal = FakeQueueChangeSignal();
    locks = FakeAppLocks();
    clock = FakeClock();
    credentials = FakeCredentialStore()
      ..accounts = AccountList(accounts: [anna, ben], activeId: anna.id);
    scheduler = FakeBackgroundScheduler()..scheduled = true;
    waits = [];
    onWait = () {};
    container = testContainer(
      clock: clock,
      instance: instance,
      store: credentials,
      scheduler: scheduler,
      folders: device,
      accountStores: stores,
      notifications: notifications,
      device: deviceState,
      queueChanges: signal,
      locks: locks,
      overrides: [
        waitProvider.overrideWithValue((duration) async {
          waits.add(duration);
          clock.advance(duration);
          onWait();
        }),
      ],
    );
  });

  /// Watches a new folder [name] holding [files] for [account].
  Future<WatchedFolder> watch(
    Account account,
    String name,
    Map<String, String> files, {
    bool allowMetered = false,
  }) async {
    final uri = device.addFolder(name, files);
    device.granted.add(uri);
    final folder = WatchedFolder(
      id: name.toLowerCase(),
      uri: uri,
      name: name,
      allowMetered: allowMetered,
    );
    await stores
        .watchedFoldersOf(account.id)
        .update((s) => s.copyWith(folders: [...s.folders, folder]));
    return folder;
  }

  Future<List<PersistedUploadItem>> queueOf(Account account) =>
      container.read(uploadQueueStoreForAccountProvider(account.id)).read();

  Future<WatchedFolderRunResult> run() =>
      WatchedFolderRun(container, l10n: l10n).run();

  test('uploads the new files of every Account\'s Watched Folders to its '
      'Instance and records each', () async {
    await watch(anna, 'Scans', {'Letter.pdf': '%PDF anna'});
    await watch(ben, 'Receipts', {'2026/Receipt.pdf': '%PDF ben'});

    final result = await run();

    expect(result.queued, 2);
    expect(result.sent, 2);
    expect(result.complete, isTrue);
    expect(instance.uploads.map((u) => u.fileName).toSet(), {
      'Letter.pdf',
      'Receipt.pdf',
    });
    expect(stores.watchedFoldersOf('anna').state.uploaded, {_sha('%PDF anna')});
    expect(stores.watchedFoldersOf('ben').state.uploaded, {_sha('%PDF ben')});
    // The app shows each file as stored, with its origin.
    final annas = await queueOf(anna);
    expect(annas.single.kind, PersistedUploadKind.processing);
    expect(annas.single.origin?.folderName, 'Scans');
    expect(annas.single.stagedPath, isNull);
    expect(stores.uploadStagingOf('anna').files, isEmpty);
    expect(signal.notified, containsAll(['anna', 'ben']));
  });

  test('files staged when the storage ran full are deleted again, as the '
      'queue cannot name them, and queued by a later run', () async {
    await watch(anna, 'Scans', {
      'Letter.pdf': '%PDF 1',
      'Invoice.pdf': '%PDF 2',
    });
    final staging = stores.uploadStagingOf('anna');
    var staged = 0;
    staging.onStaged = (_) {
      staged++;
      locks.full = true;
    };

    expect((await run()).complete, isFalse);

    // The second file is not tried: its lock cannot be had either.
    expect(staged, 1);
    expect(staging.files, isEmpty);
    expect(await queueOf(anna), isEmpty);

    staging.onStaged = null;
    locks.full = false;
    expect((await run()).sent, 2);
  });

  test('files whose queue entry cannot be saved leave no staged copy '
      'behind', () async {
    await watch(anna, 'Scans', {'Letter.pdf': '%PDF 1'});
    final staging = stores.uploadStagingOf('anna');
    staging.onStaged = (_) => locks.full = true;

    expect((await run()).complete, isFalse);

    expect(staging.files, isEmpty);
    expect(await queueOf(anna), isEmpty);
  });

  group('the upload Library', () {
    setUp(
      () => instance.libraries = const [
        FakeLibrary(id: 1, name: 'Home', role: 'editor'),
        FakeLibrary(id: 2, name: 'Company', role: 'editor'),
      ],
    );

    Future<void> choose(Account account, UploadLibrary library) => container
        .read(uploadLibraryStoreForAccountProvider(account.id))
        .write(library);

    UploadLibraryStore storeOf(Account account) =>
        container.read(uploadLibraryStoreForAccountProvider(account.id));

    test('a Watched Folder follows the setting of its Account', () async {
      await choose(anna, const UploadLibrary(id: 2, name: 'Company'));
      await watch(anna, 'Scans', {'Letter.pdf': '%PDF anna'});
      await watch(ben, 'Receipts', {'Receipt.pdf': '%PDF ben'});

      await run();

      final byFile = {for (final u in instance.uploads) u.fileName: u};
      expect(byFile['Letter.pdf']!.fields['libraryId'], ['2']);
      expect(byFile['Receipt.pdf']!.fields.containsKey('libraryId'), isFalse);
      final entry = (await queueOf(anna)).single;
      expect(entry.library?.name, 'Company');
      expect(entry.sentToDefaultLibrary, isFalse);
      expect(await storeOf(ben).read(), isNull);
    });

    test('a chosen Library no longer available is left out, and the entry '
        'is marked', () async {
      await choose(anna, const UploadLibrary(id: 9, name: 'Old'));
      await watch(anna, 'Scans', {'Letter.pdf': '%PDF anna'});

      final result = await run();

      expect(result.sent, 1);
      expect(instance.uploads.single.fields.containsKey('libraryId'), isFalse);
      final entry = (await queueOf(anna)).single;
      expect(entry.kind, PersistedUploadKind.processing);
      expect(entry.sentToDefaultLibrary, isTrue);
    });

    Future<void> giveLibrary(
      Account account,
      String folderId,
      UploadLibrary library,
    ) => stores
        .watchedFoldersOf(account.id)
        .update(
          (s) => s.updateFolder(folderId, (f) => f.copyWith(library: library)),
        );

    WatchedFolder folderOf(Account account, String folderId) =>
        stores.watchedFoldersOf(account.id).state.byId(folderId)!;

    test('a Watched Folder with its own Library sends its files there, the '
        'other folders follow the Account', () async {
      await choose(anna, const UploadLibrary(id: 1, name: 'Home'));
      await watch(anna, 'Scans', {'Letter.pdf': '%PDF scan'});
      await giveLibrary(
        anna,
        'scans',
        const UploadLibrary(id: 2, name: 'Company'),
      );
      await watch(anna, 'Photos', {'Photo.pdf': '%PDF photo'});

      await run();

      final byFile = {for (final u in instance.uploads) u.fileName: u};
      expect(byFile['Letter.pdf']!.fields['libraryId'], ['2']);
      expect(byFile['Photo.pdf']!.fields['libraryId'], ['1']);
      final byName = {for (final e in await queueOf(anna)) e.fileName: e};
      expect(byName['Letter.pdf']!.library?.name, 'Company');
      expect(byName['Photo.pdf']!.library?.name, 'Home');
      expect(notifications.watchedFolderAlerts, isEmpty);
    });

    test('a folder as in the Account follows its setting, also after it '
        'changes', () async {
      await choose(anna, const UploadLibrary(id: 1, name: 'Home'));
      final folder = await watch(anna, 'Scans', {'A.pdf': '%PDF a'});
      await run();

      await choose(anna, const UploadLibrary(id: 2, name: 'Company'));
      device.write(folder.uri, 'B.pdf', '%PDF b');
      await run();

      final byFile = {for (final u in instance.uploads) u.fileName: u};
      expect(byFile['A.pdf']!.fields['libraryId'], ['1']);
      expect(byFile['B.pdf']!.fields['libraryId'], ['2']);
    });

    test('a retry keeps the Library of its first attempt', () async {
      await watch(anna, 'Scans', {'A.pdf': '%PDF a'});
      await giveLibrary(
        anna,
        'scans',
        const UploadLibrary(id: 2, name: 'Company'),
      );
      instance.failUploads = const FakeUploadFailure.network();
      expect((await run()).failed, 1);

      await giveLibrary(
        anna,
        'scans',
        const UploadLibrary(id: 1, name: 'Home'),
      );
      instance.failUploads = null;
      expect((await run()).sent, 1);

      expect(instance.uploads.last.fields['libraryId'], ['2']);
    });

    test('a folder\'s own Library no longer available: its files go to the '
        'Instance default Library, and the user is told once', () async {
      final folder = await watch(anna, 'Scans', {'A.pdf': '%PDF a'});
      await giveLibrary(anna, 'scans', const UploadLibrary(id: 9, name: 'Old'));

      expect((await run()).sent, 1);

      expect(instance.uploads.single.fields.containsKey('libraryId'), isFalse);
      expect((await queueOf(anna)).single.sentToDefaultLibrary, isTrue);
      final alert = notifications.watchedFolderAlerts.single;
      expect(alert.title, l10n.watchedFolderLibraryUnavailableTitle);
      expect(
        alert.body,
        l10n.watchedFolderLibraryUnavailableBody('Scans', 'Old'),
      );
      expect(folderOf(anna, 'scans').libraryAlerted, isTrue);

      device.write(folder.uri, 'B.pdf', '%PDF b');
      expect((await run()).sent, 1);
      expect(notifications.watchedFolderAlerts, hasLength(1));
    });

    test('a duplicate sent to the Instance default Library does not count '
        'as the Library being back', () async {
      final folder = await watch(anna, 'Scans', {'A.pdf': '%PDF a'});
      await giveLibrary(anna, 'scans', const UploadLibrary(id: 9, name: 'Old'));
      await run();
      expect(notifications.watchedFolderAlerts, hasLength(1));

      instance.uploadOutcome = (name) => name == 'B.pdf'
          ? FakeUploadOutcome.duplicate
          : FakeUploadOutcome.stored;
      device.write(folder.uri, 'B.pdf', '%PDF b');
      await run();
      expect(folderOf(anna, 'scans').libraryAlerted, isTrue);

      device.write(folder.uri, 'C.pdf', '%PDF c');
      await run();
      expect(notifications.watchedFolderAlerts, hasLength(1));
    });

    test('once a file reaches the Library again, a later loss is told '
        'again', () async {
      final folder = await watch(anna, 'Scans', {'A.pdf': '%PDF a'});
      await giveLibrary(anna, 'scans', const UploadLibrary(id: 9, name: 'Old'));
      await run();
      expect(notifications.watchedFolderAlerts, hasLength(1));

      instance.libraries = [
        ...instance.libraries,
        const FakeLibrary(id: 9, name: 'Old', role: 'editor'),
      ];
      device.write(folder.uri, 'B.pdf', '%PDF b');
      await run();

      expect(instance.uploads.last.fields['libraryId'], ['9']);
      expect(folderOf(anna, 'scans').libraryAlerted, isFalse);
      expect(notifications.watchedFolderAlerts, hasLength(1));
    });

    test('a folder following the Account is not told about', () async {
      await choose(anna, const UploadLibrary(id: 9, name: 'Old'));
      await watch(anna, 'Scans', {'A.pdf': '%PDF a'});

      await run();

      expect((await queueOf(anna)).single.sentToDefaultLibrary, isTrue);
      expect(notifications.watchedFolderAlerts, isEmpty);
    });

    test('with the app lock on, the notification names neither the folder '
        'nor the Library', () async {
      await container
          .read(preferenceStoreProvider)
          .setBool('app_lock_enabled', true);
      await watch(anna, 'Scans', {'A.pdf': '%PDF a'});
      await giveLibrary(anna, 'scans', const UploadLibrary(id: 9, name: 'Old'));

      await run();

      final alert = notifications.watchedFolderAlerts.single;
      expect(alert.body, l10n.watchedFolderLibraryUnavailableBodyLocked);
      expect(alert.body, isNot(contains('Scans')));
      expect(alert.body, isNot(contains('Old')));
    });
  });

  test('a second run uploads nothing again', () async {
    await watch(anna, 'Scans', {'Letter.pdf': '%PDF anna'});
    await run();

    final again = await run();

    expect(again.queued, 0);
    expect(instance.uploads, hasLength(1));
  });

  test('shows the upload progress as a notification that names no file, '
      'and takes it away at the end', () async {
    await watch(anna, 'Scans', {
      'Secret Letter.pdf': '%PDF 1',
      'Secret Invoice.pdf': '%PDF 2',
    });

    await run();

    final shown = notifications.uploadProgressShown;
    expect(shown, isNotEmpty);
    expect(shown.first.title, 'Uploading from Watched Folders');
    expect(shown.first.channelName, 'Uploads from Watched Folders');
    expect(shown.last.body, '2 of 2 files');
    expect(shown.last.fraction, 1);
    expect(shown.map((s) => s.body), everyElement(isNot(contains('Secret'))));
    expect(notifications.uploadProgress, isNull);
  });

  test('a file that fails stays in the queue with its staged copy, so the '
      'app offers to try it again and the next run sends it, and is not '
      'recorded', () async {
    instance.uploadOutcome = (_) => FakeUploadOutcome.failed;
    await watch(anna, 'Scans', {'Letter.pdf': '%PDF anna'});

    final result = await run();

    expect(result.failed, 1);
    final item = (await queueOf(anna)).single;
    expect(item.kind, PersistedUploadKind.failed);
    expect(item.stagedPath, isNotNull);
    expect(stores.uploadStagingOf('anna').files, hasLength(1));
    expect(stores.watchedFoldersOf('anna').state.uploaded, isEmpty);

    // Not queued a second time: the next run sends the queued one.
    instance.uploadOutcome = (_) => FakeUploadOutcome.stored;
    final next = await run();
    expect(next.queued, 0);
    expect(next.sent, 1);
    // The failed attempt and the one that stored it.
    expect(instance.uploads, hasLength(2));
    expect(stores.watchedFoldersOf('anna').state.uploaded, hasLength(1));
  });

  test('after a gateway error, a file the Instance already holds is a '
      'duplicate, not newly stored', () async {
    instance.failUploads = const FakeUploadFailure.status(503);
    await watch(anna, 'Scans', {'Letter.pdf': '%PDF anna'});
    await run();

    final failed = (await queueOf(anna)).single;
    expect(failed.kind, PersistedUploadKind.failed);
    expect(failed.afterServerError, isTrue);
    expect(failed.afterLostAnswer, isFalse);

    instance
      ..failUploads = null
      ..uploadOutcome = (_) => FakeUploadOutcome.duplicate;
    await run();

    expect((await queueOf(anna)).single.kind, PersistedUploadKind.duplicate);
  });

  test('on a metered network, only folders that may use mobile data '
      'upload', () async {
    deviceState.metered = true;
    await watch(anna, 'Scans', {'Letter.pdf': '%PDF wifi'});
    await watch(anna, 'Phone', {'Photo.jpg': 'jpg mobile'}, allowMetered: true);
    await watch(ben, 'Receipts', {'Receipt.pdf': '%PDF ben wifi'});

    await run();

    expect(instance.uploads.map((u) => u.fileName), ['Photo.jpg']);
    final scans = stores.watchedFoldersOf('anna').state.byId('scans')!;
    expect(scans.lastSyncedAt, isNull);
  });

  test('a file queued on an unmetered network waits for one when its '
      'folder may not use mobile data', () async {
    await watch(anna, 'Scans', {'Letter.pdf': '%PDF wifi'});
    // Queued, but the network turns metered before it is sent.
    await container
        .read(uploadQueueStoreForAccountProvider('anna'))
        .merge(
          changed: [
            const PersistedUploadItem(
              id: 'queued',
              fileName: 'Letter.pdf',
              kind: PersistedUploadKind.waiting,
              createdAtMs: 0,
              stagedPath: 'staged/queued',
              idempotencyKey: 'key',
              origin: UploadOrigin(
                folderId: 'scans',
                folderName: 'Scans',
                sha256: 'abc',
              ),
            ),
          ],
        );
    deviceState.metered = true;

    await run();

    expect(instance.uploads, isEmpty);
    expect((await queueOf(anna)).single.kind, PersistedUploadKind.waiting);
  });

  test(
    'when the network turns metered between two files, the files that '
    'wait for an unmetered one stay queued and the others are sent',
    () async {
      await watch(anna, 'Scans', {
        'One.pdf': '%PDF 1',
        'Two.pdf': '%PDF 2',
        'Three.pdf': '%PDF 3',
      });
      await watch(anna, 'Phone', {
        'Photo.jpg': 'jpg mobile',
      }, allowMetered: true);
      await watch(ben, 'Receipts', {'Receipt.pdf': '%PDF ben wifi'});
      // The device leaves Wi-Fi while the first file is sent.
      instance.uploadOutcome = (_) {
        deviceState.metered = true;
        return FakeUploadOutcome.stored;
      };

      final result = await run();

      expect(result.queued, 4);
      expect(result.sent, 2);
      expect(result.failed, 0);
      expect(instance.uploads, hasLength(2));
      expect(instance.uploads.first.fileName, isNot('Photo.jpg'));
      expect(instance.uploads.last.fileName, 'Photo.jpg');
      final held = (await queueOf(anna))
          .where((i) => i.kind == PersistedUploadKind.waiting)
          .toList();
      expect(held.map((i) => i.origin?.folderId), ['scans', 'scans']);
      expect(held.map((i) => i.failedRuns), everyElement(0));
      expect(held.map((i) => i.stagedPath), everyElement(isNotNull));
      // It gave Wi-Fi a moment to come back.
      expect(waits, hasLength(UploadQueueSender.networkChecksWhenHeld));
      // The files left out do not count as sent in the notification.
      expect(notifications.uploadProgressShown.last.body, '2 of 2 files');
      // The next Account's folder waits as well.
      expect(
        stores.watchedFoldersOf('ben').state.byId('receipts')!.lastSyncedAt,
        isNull,
      );

      // Back on Wi-Fi, a later run sends them.
      instance.uploadOutcome = (_) => FakeUploadOutcome.stored;
      deviceState.metered = false;
      final next = await run();

      expect(next.sent, 3);
      expect(instance.uploads.map((u) => u.fileName).toSet(), {
        'One.pdf',
        'Two.pdf',
        'Three.pdf',
        'Photo.jpg',
        'Receipt.pdf',
      });
    },
  );

  test('a short loss of Wi-Fi does not end the run', () async {
    await watch(anna, 'Scans', {
      'One.pdf': '%PDF 1',
      'Two.pdf': '%PDF 2',
      'Three.pdf': '%PDF 3',
    });
    // Wi-Fi drops while each file is sent and is back a moment later.
    instance.uploadOutcome = (_) {
      deviceState.metered = true;
      return FakeUploadOutcome.stored;
    };
    onWait = () => deviceState.metered = false;

    final result = await run();

    expect(result.sent, 3);
    expect(result.complete, isTrue);
    expect(waits, hasLength(2));
    expect(notifications.uploadProgressShown.last.body, '3 of 3 files');
  });

  test('files held back are sent in the same run when Wi-Fi returns while a '
      'file that may use mobile data is sent', () async {
    await watch(anna, 'Scans', {'One.pdf': '%PDF 1', 'Two.pdf': '%PDF 2'});
    await watch(anna, 'Phone', {'Photo.jpg': 'jpg mobile'}, allowMetered: true);
    instance.uploadOutcome = (name) {
      deviceState.metered = name != 'Photo.jpg';
      return FakeUploadOutcome.stored;
    };

    final result = await run();

    expect(result.sent, 3);
    expect(instance.uploads[1].fileName, 'Photo.jpg');
    expect(waits, isEmpty);
  });

  test('does not wait for Wi-Fi past the time budget', () async {
    await watch(anna, 'Scans', {'One.pdf': '%PDF 1', 'Two.pdf': '%PDF 2'});
    instance.uploadOutcome = (_) {
      deviceState.metered = true;
      clock.advance(WatchedFolderRun.budget - const Duration(seconds: 7));
      return FakeUploadOutcome.stored;
    };

    final result = await run();

    expect(result.sent, 1);
    expect(waits, hasLength(1));
  });

  test('sends nothing while the app sends the Account\'s queue; the files '
      'wait for the app', () async {
    await watch(anna, 'Scans', {'Letter.pdf': '%PDF anna'});
    final lease = await locks.tryHold(uploadSendLock('anna'));

    final result = await run();

    expect(result.queued, 1);
    expect(result.sent, 0);
    expect(instance.uploads, isEmpty);
    expect((await queueOf(anna)).single.kind, PersistedUploadKind.waiting);
    await lease!.release();
  });

  test('leaves Accounts without Watched Folders alone', () async {
    await watch(ben, 'Receipts', {'Receipt.pdf': '%PDF ben'});
    await container
        .read(uploadQueueStoreForAccountProvider('anna'))
        .merge(
          changed: [
            const PersistedUploadItem(
              id: 'chosen',
              fileName: 'Chosen.pdf',
              kind: PersistedUploadKind.waiting,
              createdAtMs: 0,
            ),
          ],
        );

    await run();

    expect(instance.uploads.map((u) => u.fileName), ['Receipt.pdf']);
    expect((await queueOf(anna)).single.kind, PersistedUploadKind.waiting);
  });

  test('a run with no Watched Folders shows no notification', () async {
    final result = await run();

    expect(result.queued, 0);
    expect(notifications.uploadProgressShown, isEmpty);
  });

  test('stops starting work once its time budget is spent; the next run '
      'goes on where it stopped', () async {
    await watch(anna, 'Scans', {'One.pdf': '%PDF 1', 'Two.pdf': '%PDF 2'});
    await watch(ben, 'Receipts', {'Receipt.pdf': '%PDF ben'});
    // The first file takes the whole budget.
    instance.uploadOutcome = (_) {
      clock.advance(WatchedFolderRun.budget);
      return FakeUploadOutcome.stored;
    };

    final first = await run();

    expect(first.complete, isFalse);
    expect(first.sent, 1);
    expect(instance.uploads, hasLength(1));
    // The file not sent yet waits in the queue; Ben's folder was not
    // started.
    expect(
      (await queueOf(anna)).map((i) => i.kind),
      contains(PersistedUploadKind.waiting),
    );
    expect(
      stores.watchedFoldersOf('ben').state.byId('receipts')!.lastSyncedAt,
      isNull,
    );

    instance.uploadOutcome = (_) => FakeUploadOutcome.stored;
    final next = await run();

    expect(next.complete, isTrue);
    expect(instance.uploads.map((u) => u.fileName).toSet(), {
      'One.pdf',
      'Two.pdf',
      'Receipt.pdf',
    });
  });

  test('the sender past its deadline sends nothing and says how many files '
      'are left', () async {
    await watch(anna, 'Scans', {'One.pdf': '%PDF 1', 'Two.pdf': '%PDF 2'});
    // Only queue the files.
    final lease = await locks.tryHold(uploadSendLock('anna'));
    await run();
    await lease!.release();
    final repository = AccountUploadRepository(
      anna.credentials,
      container.read(instanceClientFactoryProvider),
    );
    addTearDown(repository.close);

    final result = await UploadQueueSender(
      accountId: 'anna',
      queue: container.read(uploadQueueStoreForAccountProvider('anna')),
      staging: stores.uploadStagingOf('anna'),
      watchedFolders: stores.watchedFoldersOf('anna'),
      repository: repository,
      locks: locks,
      signal: signal,
      now: clock.call,
      isMetered: deviceState.isMeteredNetwork,
      wait: container.read(waitProvider),
    ).send(canTrack: true, deadline: clock.now);

    expect(result.left, 2);
    expect(result.sent, 0);
    expect(instance.uploads, isEmpty);
  });

  test('a file the Instance already holds is recorded, not uploaded', () async {
    instance.version = '4.9.1';
    instance.filesHeld[_sha('%PDF held')] = 7;
    await watch(anna, 'Scans', {
      'Held.pdf': '%PDF held',
      'New.pdf': '%PDF new',
    });

    final result = await run();

    expect(result.queued, 1);
    expect(instance.uploads.map((u) => u.fileName), ['New.pdf']);
    expect(stores.watchedFoldersOf('anna').state.uploaded, {
      _sha('%PDF held'),
      _sha('%PDF new'),
    });
  });

  test('an Account that fails keeps none of the others from syncing; the '
      'run is not complete', () async {
    await watch(anna, 'Scans', {'Letter.pdf': '%PDF anna'});
    await watch(ben, 'Receipts', {'Receipt.pdf': '%PDF ben'});
    stores.watchedFoldersOf('anna').updateError = StateError('disk full');

    final result = await run();

    expect(result.complete, isFalse);
    expect(instance.uploads.map((u) => u.fileName), ['Receipt.pdf']);
    expect(stores.watchedFoldersOf('ben').state.uploaded, {_sha('%PDF ben')});
  });

  test('signing out of an Account while the run works on it leaves none of '
      'its data on the device and uploads nothing', () async {
    await watch(ben, 'Receipts', {'Receipt.pdf': '%PDF ben'});
    final staging = stores.uploadStagingOf('ben');
    staging.holdStaging = Completer<void>();

    final running = run();
    await pumpEventQueue();
    // Sign-out as the app does it: off the Accounts first, then its data
    // deleted under the Account's data lock.
    credentials.accounts = AccountList(accounts: [anna], activeId: anna.id);
    final signedOut = locks.hold(accountDataLock('ben'), () async {
      await container.read(uploadQueueStoreForAccountProvider('ben')).clear();
      await staging.clear();
      await stores.watchedFoldersOf('ben').clear();
    });
    staging.holdStaging!.complete();
    await Future.wait([running, signedOut]);

    expect(instance.uploads, isEmpty);
    expect(await queueOf(ben), isEmpty);
    expect(staging.files, isEmpty);
    expect(stores.watchedFoldersOf('ben').raw, isNull);
  });

  test('once the run paused every Watched Folder, the periodic run stops; '
      'while one still syncs, it goes on', () async {
    await watch(anna, 'Scans', {'Letter.pdf': '%PDF anna'});
    await watch(ben, 'Receipts', {'Receipt.pdf': '%PDF ben'});
    // Ben's key no longer works.
    instance.keys.remove(_otherKey);

    await run();
    expect(scheduler.scheduled, isTrue);

    instance.keys.remove(FakeInstance.validKey);
    await watch(anna, 'More', {'Invoice.pdf': '%PDF invoice'});
    await run();
    expect(
      stores.watchedFoldersOf('anna').state.folders.map((f) => f.problem),
      [
        WatchedFolderProblem.credentialRejected,
        WatchedFolderProblem.credentialRejected,
      ],
    );
    expect(scheduler.scheduled, isFalse);
  });

  test('a file the Instance took is not queued again when the process was '
      'killed before its hash entered the upload record', () async {
    final folder = await watch(anna, 'Scans', {'Letter.pdf': '%PDF anna'});
    await container
        .read(uploadQueueStoreForAccountProvider(anna.id))
        .merge(
          changed: [
            PersistedUploadItem(
              id: 'sent',
              fileName: 'Letter.pdf',
              kind: PersistedUploadKind.stored,
              createdAtMs: 0,
              documentId: 7,
              origin: UploadOrigin(
                folderId: folder.id,
                folderName: folder.name,
                sha256: _sha('%PDF anna'),
              ),
            ),
          ],
        );

    final result = await run();

    expect(result.queued, 0);
    expect(instance.uploads, isEmpty);
  });
}
