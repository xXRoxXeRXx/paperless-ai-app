import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/upload/upload_queue_store.dart';
import 'package:paperless_ai/features/upload/presentation/upload_controller.dart';
import 'package:paperless_ai/features/watched_folders/background/watched_folder_run.dart';
import 'package:paperless_ai/features/watched_folders/presentation/watched_folders_controller.dart';
import 'package:paperless_ai/l10n/generated/app_localizations_en.dart';

import '../../support/fake_account_stores.dart';
import '../../support/fake_background.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_folder_access.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_local_notifications.dart';
import '../../support/fake_preference_store.dart';
import '../../support/fake_watched_folder_store.dart';
import '../../support/test_container.dart';

/// Waits until [done] holds, for at most five seconds.
Future<void> _eventually(bool Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!done() && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

/// A Watched Folder pauses (by the user or the app) and becomes not
/// reachable; the user is told once and resumes it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeFolderAccess device;
  late FakeLocalNotifications notifications;
  late FakePreferenceStore preferences;

  setUp(() {
    device = FakeFolderAccess();
    notifications = FakeLocalNotifications();
    preferences = FakePreferenceStore();
  });

  group('in the app', () {
    late FakeInstance instance;
    late FakeWatchedFolderStore store;
    late FakeBackgroundScheduler scheduler;
    late ProviderContainer c;

    setUp(() async {
      instance = FakeInstance();
      store = FakeWatchedFolderStore();
      scheduler = FakeBackgroundScheduler();
      c = testContainer(
        instance: instance,
        store: FakeCredentialStore(fakeInstanceCredentials),
        folders: device,
        watchedFolders: store,
        notifications: notifications,
        preferences: preferences,
        scheduler: scheduler,
      );
      await c.read(connectionControllerProvider.future);
      await c.read(capabilitiesProvider.future);
    });

    WatchedFoldersController controller() =>
        c.read(watchedFoldersProvider.notifier);
    WatchedFolder folder() => store.state.folders.single;

    Future<String> watch(Map<String, String> files) async {
      final uri = device.nextPick = device.addFolder('Scans', files);
      await c.read(watchedFoldersProvider.future);
      await controller().add((await device.pick())!, uploadExisting: false);
      return uri;
    }

    Future<void> uploaded(int count) => _eventually(
      () =>
          instance.uploads.length == count &&
          c
              .read(uploadControllerProvider)
              .items
              .every((i) => i.stage != UploadStage.waiting),
    );

    test('a paused folder is skipped by every sync and resumes when '
        'switched back on', () async {
      final uri = await watch({'Letter.pdf': 'old'});
      await controller().setPaused(folder().id, paused: true);
      device.write(uri, 'Invoice.pdf', 'new');

      expect((await c.read(watchedFolderSyncProvider).sync()).queued, 0);
      expect(folder().paused, isTrue);
      expect(scheduler.scheduled, isFalse);

      await controller().setPaused(folder().id, paused: false);
      expect(scheduler.scheduled, isTrue);
      expect((await c.read(watchedFolderSyncProvider).sync()).queued, 1);
      await uploaded(1);
      expect(instance.uploads.single.fileName, 'Invoice.pdf');
    });

    test('a revoked folder becomes not reachable with exactly one '
        'notification naming it', () async {
      final uri = await watch({'Letter.pdf': 'old'});
      device.revoke(uri);
      final sync = c.read(watchedFolderSyncProvider);

      await sync.sync();
      await sync.sync();

      expect(folder().problem, WatchedFolderProblem.notReachable);
      expect(notifications.watchedFolderAlerts, hasLength(1));
      final alert = notifications.watchedFolderAlerts.single;
      expect(alert.channelName, 'Watched Folders');
      expect(alert.title, 'Watched Folder not reachable');
      expect(alert.body, contains('“Scans”'));
    });

    test('"Sync now" on a folder found not reachable cancels the job once '
        'no folder is left to sync', () async {
      final uri = await watch({'Letter.pdf': 'old'});
      expect(scheduler.scheduled, isTrue);
      device.revoke(uri);

      await controller().syncNow(folder().id);

      expect(folder().problem, WatchedFolderProblem.notReachable);
      expect(scheduler.scheduled, isFalse);
    });

    test('a deleted folder becomes not reachable too', () async {
      final uri = await watch({'Letter.pdf': 'old'});
      device.trees.remove(uri);

      await c.read(watchedFolderSyncProvider).sync();

      expect(folder().problem, WatchedFolderProblem.notReachable);
      expect(notifications.watchedFolderAlerts, hasLength(1));
    });

    test('with the app lock on, the notification names no folder', () async {
      await preferences.setBool('app_lock_enabled', true);
      final uri = await watch({'Letter.pdf': 'old'});
      device.revoke(uri);

      await c.read(watchedFolderSyncProvider).sync();

      final alert = notifications.watchedFolderAlerts.single;
      expect(alert.body, isNot(contains('Scans')));
      expect(alert.title, isNot(contains('Scans')));
    });

    test('"Grant folder access again" opens the picker at the folder and '
        'resumes it without uploading anything again', () async {
      final uri = await watch({'Letter.pdf': 'old'});
      device.revoke(uri);
      await c.read(watchedFolderSyncProvider).sync();
      device.write(uri, 'Invoice.pdf', 'new');
      device.nextPick = uri;

      expect(await controller().grantAccessAgain(folder()), isTrue);

      expect(device.pickedAt.last, uri);
      expect(folder().problem, isNull);
      expect((await c.read(watchedFolderSyncProvider).sync()).queued, 1);
      await uploaded(1);
      expect(instance.uploads.single.fileName, 'Invoice.pdf');
    });

    test('picking another folder leaves it not reachable and gives up the '
        'other folder\'s access', () async {
      final uri = await watch({'Letter.pdf': 'old'});
      device.revoke(uri);
      await c.read(watchedFolderSyncProvider).sync();
      device.nextPick = device.addFolder('Other');

      expect(await controller().grantAccessAgain(folder()), isFalse);

      expect(folder().problem, WatchedFolderProblem.notReachable);
      expect(device.released, contains('content://tree/Other'));
    });

    test('cancelling the picker changes nothing', () async {
      final uri = await watch({'Letter.pdf': 'old'});
      device.revoke(uri);
      await c.read(watchedFolderSyncProvider).sync();
      device.nextPick = null;

      expect(await controller().grantAccessAgain(folder()), isNull);
      expect(folder().problem, WatchedFolderProblem.notReachable);
    });
  });

  group('in the background run', () {
    const otherKey = 'pai_ffff0000_0therS3cret0therS3cret0';
    final anna = Account(id: 'anna', credentials: fakeInstanceCredentials);
    final ben = Account(
      id: 'ben',
      credentials: Credentials(
        url: InstanceUrl.parse(FakeInstance.baseUrl),
        apiKey: otherKey,
      ),
    );

    late FakeAccountStores stores;
    late FakeInstance instance;
    late ProviderContainer c;

    ProviderContainer container(Map<String, FakeApiKey> keys) {
      instance = FakeInstance(keys: keys);
      return testContainer(
        instance: instance,
        store: FakeCredentialStore()
          ..accounts = AccountList(accounts: [anna, ben], activeId: 'anna'),
        folders: device,
        accountStores: stores,
        notifications: notifications,
        preferences: preferences,
      );
    }

    setUp(() => stores = FakeAccountStores());

    Future<void> watch(Account account, String name) async {
      final uri = device.addFolder(name, {'$name.pdf': '%PDF $name'});
      device.granted.add(uri);
      await stores
          .watchedFoldersOf(account.id)
          .update(
            (s) => s.copyWith(
              folders: [
                ...s.folders,
                WatchedFolder(id: name.toLowerCase(), uri: uri, name: name),
              ],
            ),
          );
    }

    Future<WatchedFolderRunResult> run() =>
        WatchedFolderRun(c, l10n: AppLocalizationsEn()).run();

    WatchedFolder folderOf(Account account) =>
        stores.watchedFoldersOf(account.id).state.folders.single;

    Future<List<PersistedUploadItem>> queueOf(Account account) =>
        c.read(uploadQueueStoreForAccountProvider(account.id)).read();

    test('a rejected credential pauses the Account\'s folders with one '
        'notification; the other Account goes on', () async {
      c = container({FakeInstance.validKey: const FakeApiKey()});
      await watch(anna, 'Scans');
      await watch(ben, 'Receipts');

      await run();
      await run();

      expect(folderOf(ben).problem, WatchedFolderProblem.credentialRejected);
      // Its new file is not queued, and the folder was not synced.
      expect(await queueOf(ben), isEmpty);
      expect(folderOf(ben).lastSyncedAt, isNull);
      expect(folderOf(anna).problem, isNull);
      expect(instance.uploads.map((u) => u.fileName), ['Scans.pdf']);
      expect(notifications.watchedFolderAlerts, hasLength(1));
      final alert = notifications.watchedFolderAlerts.single;
      expect(alert.title, 'Watched Folders paused');
      expect(alert.body, contains('rejected'));
      expect(alert.body, isNot(contains('Receipts')));
    });

    test('lost upload Capabilities pause the folders with one notification; '
        'resuming by hand syncs them again', () async {
      c = container({
        FakeInstance.validKey: const FakeApiKey(),
        otherKey: const FakeApiKey(scopes: {'read'}),
      });
      await watch(ben, 'Receipts');

      await run();
      await run();

      expect(folderOf(ben).problem, WatchedFolderProblem.uploadNotAllowed);
      expect(await queueOf(ben), isEmpty);
      expect(folderOf(ben).lastSyncedAt, isNull);
      expect(notifications.watchedFolderAlerts, hasLength(1));
      expect(
        notifications.watchedFolderAlerts.single.body,
        contains('may no longer upload'),
      );
      expect(instance.uploads, isEmpty);

      instance.keys[otherKey] = const FakeApiKey();
      final store = stores.watchedFoldersOf('ben');
      await store.update(
        (s) => s.copyWith(
          folders: [for (final f in s.folders) f.copyWith(clearProblem: true)],
        ),
      );
      await run();

      expect(instance.uploads.map((u) => u.fileName), ['Receipts.pdf']);
      expect(folderOf(ben).lastSyncedAt, isNotNull);
    });

    test('a folder the user paused stays paused by them when the app '
        'pauses the others', () async {
      c = container({FakeInstance.validKey: const FakeApiKey()});
      await watch(ben, 'Receipts');
      await watch(ben, 'Bills');
      await stores
          .watchedFoldersOf('ben')
          .update(
            (s) => s.copyWith(
              folders: [
                for (final f in s.folders)
                  f.id == 'bills' ? f.copyWith(paused: true) : f,
              ],
            ),
          );

      await run();

      final folders = stores.watchedFoldersOf('ben').state.folders;
      final receipts = folders.firstWhere((f) => f.id == 'receipts');
      final bills = folders.firstWhere((f) => f.id == 'bills');
      expect(receipts.problem, WatchedFolderProblem.credentialRejected);
      expect(bills.problem, isNull);
      expect(bills.paused, isTrue);
      expect(notifications.watchedFolderAlerts, hasLength(1));
    });

    test('a folder that is not reachable is told about once, then '
        'skipped', () async {
      c = container({FakeInstance.validKey: const FakeApiKey()});
      await watch(anna, 'Scans');
      device.revoke('content://tree/Scans');

      await run();
      await run();

      expect(folderOf(anna).problem, WatchedFolderProblem.notReachable);
      expect(notifications.watchedFolderAlerts, hasLength(1));
    });

    test('a folder the user paused is skipped', () async {
      c = container({FakeInstance.validKey: const FakeApiKey()});
      await watch(anna, 'Scans');
      await stores
          .watchedFoldersOf('anna')
          .update(
            (s) => s.copyWith(
              folders: [for (final f in s.folders) f.copyWith(paused: true)],
            ),
          );

      final result = await run();

      expect(result.queued, 0);
      expect(instance.uploads, isEmpty);
      expect(notifications.watchedFolderAlerts, isEmpty);
    });
  });
}
