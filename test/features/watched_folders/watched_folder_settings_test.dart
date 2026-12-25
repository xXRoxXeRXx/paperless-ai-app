import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/upload/folder_access.dart';
import 'package:paperless_ai/core/upload/watched_folder_store.dart';
import 'package:paperless_ai/core/widgets/app_list_item.dart';
import 'package:paperless_ai/features/upload/presentation/upload_controller.dart';

import '../../support/app_shell.dart';
import '../../support/fake_account_stores.dart';
import '../../support/fake_app_locks.dart';
import '../../support/fake_background.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_folder_access.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_local_notifications.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/fake_watched_folder_store.dart';
import '../../support/test_app.dart';

const _otherKey = 'pai_ffff0000_0therS3cret0therS3cret0';

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    100,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

void main() {
  late FakeFolderAccess device;
  late FakeWatchedFolderStore store;
  late FakeInstance instance;
  late FakeBackgroundScheduler scheduler;
  late FakeDeviceState deviceState;
  late FakeLocalNotifications notifications;

  setUp(() {
    device = FakeFolderAccess();
    store = FakeWatchedFolderStore();
    instance = FakeInstance();
    scheduler = FakeBackgroundScheduler();
    deviceState = FakeDeviceState();
    notifications = FakeLocalNotifications();
  });

  Future<void> start(
    WidgetTester tester, {
    bool android = true,
    FakeCredentialStore? credentials,
    FakeAccountStores? accountStores,
  }) async {
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: credentials ?? FakeCredentialStore(fakeInstanceCredentials),
      folders: device,
      watchedFolders: accountStores == null ? store : null,
      accountStores: accountStores,
      scheduler: scheduler,
      device: deviceState,
      notifications: notifications,
      overrides: [watchedFoldersSupportedProvider.overrideWithValue(android)],
    );
    await openSettings(tester);
  }

  /// Confirms the last step of adding a folder, the device tag sheet, as
  /// it opens (the tag left off).
  Future<void> finishSetup(WidgetTester tester) async {
    if (find.text('Tag uploads with the device name').evaluate().isEmpty) {
      return;
    }
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
  }

  Future<void> tapAdd(WidgetTester tester, {bool finish = true}) async {
    await _scrollTo(tester, find.text('Add Watched Folder'));
    await tester.tap(find.text('Add Watched Folder'));
    await tester.pumpAndSettle();
    if (finish) await finishSetup(tester);
  }

  testWidgets('adding a folder asks about the files already in it and '
      'uploads them when confirmed', (tester) async {
    device.nextPick = device.addFolder('Scans', {
      'Letter.pdf': '%PDF-1.4 Letter',
      '2026/Invoice.pdf': '%PDF-1.4 Invoice',
      '.hidden.pdf': 'hidden',
    });
    await start(tester);

    await tapAdd(tester);
    expect(find.text('Upload the files already in “Scans”?'), findsOneWidget);
    expect(
      find.textContaining('subfolders hold 2 files the app can upload'),
      findsOneWidget,
    );
    await tester.tap(find.text('Upload 2 files'));
    await tester.pumpAndSettle();
    await finishSetup(tester);

    expect(find.text('Watching “Scans”'), findsOneWidget);
    await _scrollTo(tester, find.text('Scans'));
    expect(find.textContaining('Last synced'), findsOneWidget);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    expect(instance.uploads.map((u) => u.fileName).toSet(), {
      'Letter.pdf',
      'Invoice.pdf',
    });
  });

  testWidgets('"Only new files" adds the folder and uploads nothing', (
    tester,
  ) async {
    device.nextPick = device.addFolder('Scans', {'Letter.pdf': 'x'});
    await start(tester);

    await tapAdd(tester);
    await tester.tap(find.text('Only new files'));
    await tester.pumpAndSettle();
    await finishSetup(tester);

    await _scrollTo(tester, find.text('Scans'));
    expect(find.text('Scans'), findsOneWidget);
    expect(instance.uploads, isEmpty);
    expect(store.state.uploaded, hasLength(1));
  });

  testWidgets('a folder that can no longer be read when it is added is not '
      'added, and the user is told', (tester) async {
    final uri = device.nextPick = device.addFolder('Scans', {
      'Letter.pdf': 'x',
    });
    await start(tester);

    await tapAdd(tester);
    device.revoke(uri);
    await tester.tap(find.text('Only new files'));
    await tester.pumpAndSettle();
    await finishSetup(tester);

    expect(find.textContaining("The folder can't be read"), findsOneWidget);
    expect(find.text('Watching “Scans”'), findsNothing);
    expect(store.state.folders, isEmpty);
    expect(device.released, [uri]);
  });

  for (final whileCounting in [true, false]) {
    testWidgets('a folder whose listing fails unexpectedly is not added, and '
        'the user is told (while counting: $whileCounting)', (tester) async {
      final uri = device.nextPick = device.addFolder('Scans', {
        'Letter.pdf': 'x',
      });
      final error = PlatformException(code: 'FOLDER_ACCESS_FAILED');
      await start(tester);

      if (whileCounting) device.listError = error;
      await tapAdd(tester);
      if (!whileCounting) {
        device.listError = error;
        await tester.tap(find.text('Only new files'));
        await tester.pumpAndSettle();
        await finishSetup(tester);
      }

      expect(find.textContaining("The folder can't be read"), findsOneWidget);
      expect(store.state.folders, isEmpty);
      expect(device.released, [uri]);
    });
  }

  testWidgets('cancelling the question adds nothing and gives up the access', (
    tester,
  ) async {
    final uri = device.nextPick = device.addFolder('Scans', {
      'Letter.pdf': 'x',
    });
    await start(tester);

    await tapAdd(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(store.state.folders, isEmpty);
    expect(device.released, [uri]);
    expect(find.text('Scans'), findsNothing);
  });

  testWidgets('picking a folder that is watched already asks nothing and '
      'says so', (tester) async {
    device.nextPick = device.addFolder('Scans', {'Letter.pdf': 'x'});
    await start(tester);
    await tapAdd(tester);
    await tester.tap(find.text('Only new files'));
    await tester.pumpAndSettle();
    await finishSetup(tester);

    await tapAdd(tester);

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('“Scans” is already a Watched Folder'), findsOneWidget);
    expect(store.state.folders, hasLength(1));
    expect(device.released, isEmpty);
  });

  testWidgets('an empty folder is added without a question', (tester) async {
    device.nextPick = device.addFolder('Empty');
    await start(tester);

    await tapAdd(tester);

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Watching “Empty”'), findsOneWidget);
  });

  testWidgets('Sync now uploads new files and says how many', (tester) async {
    final uri = device.addFolder('Scans');
    device.nextPick = uri;
    await start(tester);
    await tapAdd(tester);
    device.write(uri, 'New.pdf', '%PDF-1.4 New');

    await tester.tap(find.byTooltip('Watched Folder actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sync now'));
    await tester.pumpAndSettle();

    expect(find.text('1 new file is being uploaded'), findsOneWidget);
  });

  testWidgets('Sync now of a Wi-Fi-only folder on mobile data queues new '
      'files and says that they wait', (tester) async {
    final uri = device.addFolder('Scans');
    device.nextPick = uri;
    await start(tester);
    await tapAdd(tester);
    device.write(uri, 'New.pdf', '%PDF-1.4 New');
    deviceState.metered = true;

    await tester.tap(find.byTooltip('Watched Folder actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sync now'));
    await tester.pumpAndSettle();

    expect(find.text('1 new file will be uploaded on Wi-Fi'), findsOneWidget);
    expect(instance.uploads, isEmpty);
  });

  testWidgets('Sync now says nothing about new files once the user switched '
      'the Account while they were read', (tester) async {
    final uri = device.addFolder('Scans');
    device.nextPick = uri;
    instance.keys[_otherKey] = const FakeApiKey();
    await start(
      tester,
      accountStores: FakeAccountStores(),
      credentials: FakeCredentialStore()
        ..accounts = AccountList(
          accounts: [
            Account(id: 'active', credentials: fakeInstanceCredentials),
            Account(
              id: 'other',
              credentials: Credentials(
                url: InstanceUrl.parse(FakeInstance.baseUrl),
                apiKey: _otherKey,
              ),
            ),
          ],
          activeId: 'active',
        ),
    );
    await tapAdd(tester);
    // Let the message about the added folder go.
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    device.write(uri, 'New.pdf', '%PDF-1.4 New');
    device.holdRead = Completer<void>();
    final container = ProviderScope.containerOf(
      tester.element(find.byTooltip('Watched Folder actions')),
    );

    await tester.tap(find.byTooltip('Watched Folder actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sync now'));
    await tester.pumpAndSettle();
    expect(device.readHeld.isCompleted, isTrue);
    await container
        .read(connectionControllerProvider.notifier)
        .switchAccount('other');
    await tester.pumpAndSettle();
    device.holdRead!.complete();
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsNothing);
    expect(instance.uploads, isEmpty);
  });

  testWidgets('Sync now of a folder that can no longer be read says so', (
    tester,
  ) async {
    final uri = device.addFolder('Scans');
    device.nextPick = uri;
    await start(tester);
    await tapAdd(tester);
    device.revoke(uri);

    await tester.tap(find.byTooltip('Watched Folder actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sync now'));
    await tester.pumpAndSettle();

    expect(find.textContaining("The folder can't be read"), findsOneWidget);
  });

  testWidgets('Remove asks first, then stops watching the folder', (
    tester,
  ) async {
    device.nextPick = device.addFolder('Scans');
    await start(tester);
    await tapAdd(tester);

    await tester.tap(find.byTooltip('Watched Folder actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Remove “Scans”?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Remove').last);
    await tester.pumpAndSettle();

    expect(find.text('Scans'), findsNothing);
    expect(store.state.folders, isEmpty);
  });

  testWidgets('lists only the active Account\'s Watched Folders', (
    tester,
  ) async {
    final other = Account(
      id: 'other',
      credentials: Credentials(
        url: InstanceUrl.parse(FakeInstance.baseUrl),
        apiKey: _otherKey,
      ),
    );
    final active = Account(id: 'active', credentials: fakeInstanceCredentials);
    final stores = FakeAccountStores();
    await stores
        .watchedFoldersOf('other')
        .update(
          (s) => s.copyWith(
            folders: [
              const WatchedFolder(id: 'f', uri: 'content://x', name: 'Theirs'),
            ],
          ),
        );
    instance.keys[_otherKey] = const FakeApiKey();

    await start(
      tester,
      credentials: FakeCredentialStore()
        ..accounts = AccountList(accounts: [active, other], activeId: 'active'),
      accountStores: stores,
    );
    await _scrollTo(tester, find.text('Add Watched Folder'));

    expect(find.text('Theirs'), findsNothing);
  });

  testWidgets('the last step of adding suggests the device name; with the '
      'switch on, every upload from the folder carries the tag', (
    tester,
  ) async {
    deviceState.name = 'Alex’s phone';
    device.nextPick = device.addFolder('Scans', {'Letter.pdf': '%PDF a'});
    await start(tester);
    await tapAdd(tester);
    await tester.tap(find.text('Upload 1 file'));
    await tester.pumpAndSettle();

    expect(find.text('Add “Scans”'), findsOneWidget);
    final field = find.widgetWithText(TextField, 'Tag name');
    expect(tester.widget<TextField>(field).enabled, isFalse);
    expect(find.text('Alex’s phone'), findsOneWidget);

    await tester.tap(find.text('Tag uploads with the device name'));
    await tester.pumpAndSettle();
    await tester.enterText(field, 'Work phone');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();

    expect(
      store.state.folders.single.deviceTag,
      const DeviceTag(name: 'Work phone'),
    );
    expect(instance.uploads.single.fields['tags'], ['Work phone']);
    await _scrollTo(tester, find.text('Scans'));
    expect(find.textContaining('Tag “Work phone”'), findsOneWidget);
  });

  testWidgets('cancelling the last step adds nothing and gives up the '
      'access', (tester) async {
    final uri = device.nextPick = device.addFolder('Empty');
    await start(tester);
    await tapAdd(tester, finish: false);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(store.state.folders, isEmpty);
    expect(device.released, [uri]);
  });

  testWidgets('"Device tag" in the action menu switches the tag off', (
    tester,
  ) async {
    await store.update(
      (s) => s.copyWith(
        folders: [
          const WatchedFolder(
            id: 'scans',
            uri: 'content://tree/Scans',
            name: 'Scans',
            deviceTag: DeviceTag(name: 'Pixel 8'),
          ),
        ],
      ),
    );
    await start(tester);
    await _scrollTo(tester, find.text('Scans'));

    await tester.tap(find.byTooltip('Watched Folder actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Device tag'));
    await tester.pumpAndSettle();
    expect(find.text('Pixel 8'), findsOneWidget);
    await tester.tap(find.text('Tag uploads with the device name'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(store.state.folders.single.deviceTag, isNull);
    expect(
      find.text('Uploads from “Scans” are no longer tagged'),
      findsOneWidget,
    );
  });

  testWidgets('a missing tag shows at the folder and in its sheet; saving '
      'it again sets it up again', (tester) async {
    await store.update(
      (s) => s.copyWith(
        folders: [
          const WatchedFolder(
            id: 'scans',
            uri: 'content://tree/Scans',
            name: 'Scans',
            deviceTag: DeviceTag(name: 'Pixel 8', missing: true),
          ),
        ],
      ),
    );
    await start(tester);
    await _scrollTo(tester, find.text('Scans'));
    expect(find.textContaining('Tag “Pixel 8” missing'), findsOneWidget);

    await tester.tap(find.byTooltip('Watched Folder actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Device tag'));
    await tester.pumpAndSettle();
    expect(find.textContaining('no longer exists'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(
      store.state.folders.single.deviceTag,
      const DeviceTag(name: 'Pixel 8'),
    );
    expect(
      find.text('Uploads from “Scans” are tagged “Pixel 8”'),
      findsOneWidget,
    );
  });

  testWidgets('on Paperless-ngx without the permission to add tags, only an '
      'existing tag can be used', (tester) async {
    final ngx = FakeNgxInstance(
      users: [
        FakeNgxUser(
          id: 3,
          username: FakeNgxInstance.validUsername,
          password: FakeNgxInstance.validPassword,
          token: FakeNgxInstance.validToken,
          permissions: {...allNgxDocumentPermissions}..remove('add_tag'),
        ),
      ],
    )..tags = [const FakeNgxItem(id: 41, name: 'Scanner')];
    device.nextPick = device.addFolder('Empty');
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      httpAdapter: ngx,
      store: FakeCredentialStore(
        Credentials(
          url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
          apiKey: FakeNgxInstance.validToken,
          instanceType: InstanceType.paperlessNgx,
        ),
      ),
      folders: device,
      watchedFolders: store,
      scheduler: scheduler,
      device: deviceState,
      notifications: notifications,
      overrides: [watchedFoldersSupportedProvider.overrideWithValue(true)],
    );
    await openSettings(tester);
    await tapAdd(tester, finish: false);

    expect(find.textContaining('must be an existing tag'), findsOneWidget);
    await tester.tap(find.text('Tag uploads with the device name'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(find.textContaining('There is no tag “Pixel 8”'), findsOneWidget);
    expect(store.state.folders, isEmpty);
    expect(ngx.created['/api/tags/'], isNull);

    await tester.enterText(
      find.widgetWithText(TextField, 'Tag name'),
      'Scanner',
    );
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(
      store.state.folders.single.deviceTag,
      const DeviceTag(name: 'Scanner', id: 41),
    );
  });

  testWidgets('is hidden on iOS', (tester) async {
    await start(tester, android: false);

    expect(find.text('Add Watched Folder'), findsNothing);
  });

  testWidgets('is hidden when the API Key may not upload', (tester) async {
    instance = FakeInstance(
      keys: {
        FakeInstance.validKey: const FakeApiKey(
          scopes: {'read', 'write', 'metadata'},
        ),
      },
    );
    await start(tester);

    expect(find.text('Add Watched Folder'), findsNothing);
  });

  Future<void> openActions(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Watched Folder actions'));
    await tester.pumpAndSettle();
  }

  testWidgets('a folder uploads on Wi-Fi only until its action menu lets it '
      'use mobile data too, and back', (tester) async {
    device.nextPick = device.addFolder('Scans');
    await start(tester);
    await tapAdd(tester);
    expect(find.textContaining('Wi-Fi only'), findsOneWidget);

    await openActions(tester);
    await tester.tap(find.text('Upload on mobile data too'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Wi-Fi and mobile data'), findsOneWidget);
    expect(store.state.folders.single.allowMetered, isTrue);
    expect(scheduler.unmeteredOnly, isFalse);

    await openActions(tester);
    await tester.tap(find.text('Upload on Wi-Fi only'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Wi-Fi only'), findsOneWidget);
    expect(store.state.folders.single.allowMetered, isFalse);
    expect(scheduler.unmeteredOnly, isTrue);
  });

  group('the Library of a folder', () {
    testWidgets('with two writable Libraries, the menu gives the folder its '
        'own Library, and its row names it', (tester) async {
      instance.libraries = const [
        FakeLibrary(id: 1, name: 'Home', role: 'editor'),
        FakeLibrary(id: 2, name: 'Company', role: 'editor'),
      ];
      device.nextPick = device.addFolder('Scans');
      await start(tester);
      await tapAdd(tester);
      expect(find.textContaining('Library: Instance default'), findsOneWidget);

      await openActions(tester);
      await tester.tap(find.text('Library'));
      await tester.pumpAndSettle();
      expect(find.text('Library of “Scans”'), findsOneWidget);
      expect(find.text('As in the account (Instance default)'), findsOneWidget);
      await tester.tap(find.text('Company'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(store.state.folders.single.library?.id, 2);
      expect(find.text('Uploads from “Scans” go to Company'), findsOneWidget);
      expect(find.textContaining('Library: Company'), findsOneWidget);

      await openActions(tester);
      await tester.tap(find.text('Library'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('As in the account (Instance default)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(store.state.folders.single.library, isNull);
      expect(
        find.text('Uploads from “Scans” follow the account\'s upload library'),
        findsOneWidget,
      );
    });

    testWidgets('Libraries sharing a name can each be chosen', (tester) async {
      instance.libraries = const [
        FakeLibrary(id: 3, name: 'Archive', role: 'editor'),
        FakeLibrary(id: 7, name: 'Archive', role: 'editor'),
      ];
      device.nextPick = device.addFolder('Scans');
      await start(tester);
      await tapAdd(tester);

      await openActions(tester);
      await tester.tap(find.text('Library'));
      await tester.pumpAndSettle();
      expect(find.text('Archive'), findsOneWidget);
      expect(find.text('Archive (2)'), findsOneWidget);
      await tester.tap(find.text('Archive'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(store.state.folders.single.library?.id, 3);

      await openActions(tester);
      await tester.tap(find.text('Library'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Archive (2)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(store.state.folders.single.library?.id, 7);
    });

    testWidgets('with a single writable Library, there is no Library to '
        'choose', (tester) async {
      instance.libraries = const [
        FakeLibrary(id: 1, name: 'Home', role: 'editor'),
        FakeLibrary(id: 2, name: 'Company', role: 'viewer'),
      ];
      device.nextPick = device.addFolder('Scans');
      await start(tester);
      await tapAdd(tester);

      expect(find.textContaining('Library:'), findsNothing);
      await openActions(tester);
      expect(find.text('Library'), findsNothing);
    });
  });

  testWidgets('adding the first folder schedules the background job on '
      'unmetered networks; removing the last cancels it', (tester) async {
    device.nextPick = device.addFolder('Scans');
    await start(tester);
    expect(scheduler.scheduled, isFalse);

    await tapAdd(tester);
    expect(scheduler.scheduled, isTrue);
    expect(scheduler.unmeteredOnly, isTrue);

    await openActions(tester);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Remove').last);
    await tester.pumpAndSettle();

    expect(scheduler.scheduled, isFalse);
  });

  testWidgets('after adding, it asks to allow notifications for the upload '
      'progress, and offers the battery settings while optimisation holds '
      'the app back', (tester) async {
    deviceState.batteryOptimized = true;
    device.nextPick = device.addFolder('Scans');
    await start(tester);

    await tapAdd(tester);

    expect(notifications.permissionRequests, 1);
    expect(find.text('Upload in the background?'), findsOneWidget);
    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();
    expect(deviceState.settingsOpened, 1);
    expect(find.text('Upload in the background?'), findsNothing);
  });

  testWidgets('a second tap on "Add Watched Folder" while adding is under '
      'way opens no second picker', (tester) async {
    device.nextPick = device.addFolder('Scans');
    device.holdPick = Completer<void>();
    await start(tester);
    await _scrollTo(tester, find.text('Add Watched Folder'));

    await tester.tap(find.text('Add Watched Folder'));
    await tester.pump();
    await tester.tap(find.text('Add Watched Folder'));
    await tester.pump();
    expect(device.pickedAt, hasLength(1));

    device.holdPick!.complete();
    await tester.pumpAndSettle();
    await finishSetup(tester);
    expect(notifications.permissionRequests, 1);

    // Once done, adding works again.
    device.holdPick = null;
    device.nextPick = device.addFolder('Receipts');
    await tapAdd(tester);
    expect(device.pickedAt, hasLength(2));
  });

  testWidgets('"Not now" closes the battery hint without opening the '
      'settings', (tester) async {
    deviceState.batteryOptimized = true;
    device.nextPick = device.addFolder('Scans');
    await start(tester);
    await tapAdd(tester);

    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();

    expect(deviceState.settingsOpened, 0);
    expect(store.state.folders, hasLength(1));
  });

  testWidgets('no battery hint when nothing holds the app back', (
    tester,
  ) async {
    device.nextPick = device.addFolder('Scans');
    await start(tester);

    await tapAdd(tester);

    expect(find.text('Upload in the background?'), findsNothing);
  });

  testWidgets('on app start, an Account\'s Watched Folder schedules the '
      'background job and runs it once', (tester) async {
    final stores = FakeAccountStores();
    await stores
        .watchedFoldersOf('other')
        .update(
          (s) => s.copyWith(
            folders: [
              const WatchedFolder(
                id: 'f',
                uri: 'content://x',
                name: 'Theirs',
                allowMetered: true,
              ),
            ],
          ),
        );
    final other = Account(
      id: 'other',
      credentials: Credentials(
        url: InstanceUrl.parse(FakeInstance.baseUrl),
        apiKey: _otherKey,
      ),
    );
    final active = Account(id: 'active', credentials: fakeInstanceCredentials);
    instance.keys[_otherKey] = const FakeApiKey();

    await start(
      tester,
      credentials: FakeCredentialStore()
        ..accounts = AccountList(accounts: [active, other], activeId: 'active'),
      accountStores: stores,
    );

    expect(scheduler.scheduled, isTrue);
    expect(scheduler.unmeteredOnly, isFalse);
    expect(scheduler.runs, [false]);
  });

  testWidgets('on app start without Watched Folders, no job runs', (
    tester,
  ) async {
    await start(tester);

    expect(scheduler.scheduled, isFalse);
    expect(scheduler.runs, isEmpty);
  });

  testWidgets('off Android nothing is scheduled', (tester) async {
    await store.update(
      (s) => s.copyWith(
        folders: [const WatchedFolder(id: 'f', uri: 'content://x', name: 'S')],
      ),
    );
    await start(tester, android: false);

    expect(scheduler.runs, isEmpty);
  });

  /// The switch in the row of the folder [name].
  Finder switchOf(String name) => find.descendant(
    of: find.ancestor(of: find.text(name), matching: find.byType(AppListItem)),
    matching: find.byType(Switch),
  );

  /// Stores [folder] for the active Account before the app starts.
  Future<void> stored(WatchedFolder folder) =>
      store.update((s) => s.copyWith(folders: [...s.folders, folder]));

  const scans = WatchedFolder(
    id: 'scans',
    uri: 'content://tree/Scans',
    name: 'Scans',
  );

  testWidgets('a running folder row says so, with its switch on', (
    tester,
  ) async {
    await stored(scans);
    await start(tester);
    await _scrollTo(tester, find.text('Scans'));

    expect(
      find.text('Watched Folder · Wi-Fi only · Not synced yet'),
      findsOneWidget,
    );
    expect(tester.widget<Switch>(switchOf('Scans')).value, isTrue);
  });

  testWidgets('the switch pauses the folder and resumes it', (tester) async {
    await stored(scans);
    await start(tester);
    await _scrollTo(tester, find.text('Scans'));

    await tester.tap(switchOf('Scans'));
    await tester.pumpAndSettle();

    expect(find.text('Paused · Wi-Fi only · Not synced yet'), findsOneWidget);
    expect(store.state.folders.single.paused, isTrue);
    await openActions(tester);
    expect(find.text('Sync now'), findsNothing);
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();

    await tester.tap(switchOf('Scans'));
    await tester.pumpAndSettle();

    expect(store.state.folders.single.paused, isFalse);
    expect(find.textContaining('Watched Folder ·'), findsOneWidget);
  });

  testWidgets('says so when the switch cannot be saved', (tester) async {
    await stored(scans);
    await start(tester);
    await _scrollTo(tester, find.text('Scans'));
    store.updateError = lockUnavailable;

    await tester.tap(switchOf('Scans'));
    await tester.pumpAndSettle();

    expect(find.textContaining("That didn't work"), findsOneWidget);
    expect(tester.widget<Switch>(switchOf('Scans')).value, isTrue);
  });

  for (final action in ['Sync now', 'Upload on mobile data too']) {
    testWidgets('says so when "$action" fails on the device', (tester) async {
      device.granted.add(device.addFolder('Scans', {'Letter.pdf': 'x'}));
      await stored(scans);
      await start(tester);
      await _scrollTo(tester, find.text('Scans'));
      store.updateError = lockUnavailable;

      await openActions(tester);
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();

      expect(find.textContaining("That didn't work"), findsOneWidget);
    });
  }

  testWidgets('a folder that cannot be stored is not added: the user is '
      'told, and the access is given up', (tester) async {
    final uri = device.nextPick = device.addFolder('Empty');
    await start(tester);
    store.updateError = lockUnavailable;

    await tapAdd(tester);

    expect(find.textContaining("That didn't work"), findsOneWidget);
    expect(find.text('Watching “Empty”'), findsNothing);
    expect(device.released, [uri]);
  });

  testWidgets('a folder whose first sync fails is shown and synced in the '
      'background', (tester) async {
    device.nextPick = device.addFolder('Scans', {'Letter.pdf': 'x'});
    device.holdRead = Completer<void>();
    await start(tester);
    await tapAdd(tester);
    await tester.tap(find.text('Upload 1 file'));
    await tester.pumpAndSettle();
    await finishSetup(tester);
    expect(device.readHeld.isCompleted, isTrue);
    store.updateError = lockUnavailable;
    device.holdRead!.complete();
    await tester.pumpAndSettle();

    expect(find.text('Watching “Scans”'), findsOneWidget);
    await _scrollTo(tester, find.text('Scans'));
    expect(switchOf('Scans'), findsOneWidget);
    expect(device.released, isEmpty);
    expect(scheduler.scheduled, isTrue);
  });

  testWidgets('a folder that is not reachable has no switch and offers '
      '"Grant folder access again", which resumes it', (tester) async {
    device.addFolder('Scans');
    await stored(scans.copyWith(problem: WatchedFolderProblem.notReachable));
    await start(tester);
    await _scrollTo(tester, find.text('Scans'));

    expect(find.textContaining('Not reachable ·'), findsOneWidget);
    expect(switchOf('Scans'), findsNothing);
    await openActions(tester);
    expect(find.text('Sync now'), findsNothing);

    device.nextPick = scans.uri;
    await tester.tap(find.text('Grant folder access again'));
    await tester.pumpAndSettle();

    expect(device.pickedAt.last, scans.uri);
    expect(find.text('“Scans” is watched again'), findsOneWidget);
    expect(store.state.folders.single.problem, isNull);
    expect(switchOf('Scans'), findsOneWidget);
  });

  testWidgets('a folder the app paused says why; switching it on resumes '
      'it', (tester) async {
    await stored(
      scans.copyWith(problem: WatchedFolderProblem.credentialRejected),
    );
    await stored(
      const WatchedFolder(
        id: 'phone',
        uri: 'content://tree/Phone',
        name: 'Phone',
        problem: WatchedFolderProblem.uploadNotAllowed,
      ),
    );
    await start(tester);
    await _scrollTo(tester, find.text('Phone'));

    expect(find.textContaining('Paused: sign-in rejected ·'), findsOneWidget);
    expect(
      find.textContaining('Paused: uploads no longer allowed ·'),
      findsOneWidget,
    );

    await tester.ensureVisible(switchOf('Scans'));
    await tester.pumpAndSettle();
    await tester.tap(switchOf('Scans'));
    await tester.pumpAndSettle();

    expect(store.state.byId('scans')!.problem, isNull);
    expect(store.state.byId('scans')!.paused, isFalse);
  });

  testWidgets('a folder row counts its files not on the Instance yet', (
    tester,
  ) async {
    final gate = instance.uploadGate = Completer<void>();
    final uri = device.nextPick = device.addFolder('Scans', {
      'Letter.pdf': 'a',
      'Invoice.pdf': 'b',
    });
    await start(tester);
    await tapAdd(tester);
    await tester.tap(find.text('Upload 2 files'));
    await tester.pumpAndSettle();
    await finishSetup(tester);
    await _scrollTo(tester, find.text('Scans'));

    expect(find.textContaining('2 files waiting'), findsOneWidget);
    expect(uri, isNotEmpty);
    gate.complete();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('waiting'), findsNothing);
  });

  testWidgets('a file that failed to upload is not counted as waiting', (
    tester,
  ) async {
    device.nextPick = device.addFolder('Scans', {'Letter.pdf': 'a'});
    await start(tester);
    instance.serverErrorStatus = 502;
    await tapAdd(tester);
    await tester.tap(find.text('Upload 1 file'));
    await tester.pumpAndSettle();
    await finishSetup(tester);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('Scans'));

    expect(
      ProviderScope.containerOf(tester.element(find.text('Scans')))
          .read(uploadControllerProvider)
          .items
          .single
          .stage,
      UploadStage.failed,
    );
    expect(find.textContaining('waiting'), findsNothing);
  });

  testWidgets('once the key may no longer upload, the folders still show '
      'but no folder can be added', (tester) async {
    await stored(
      scans.copyWith(problem: WatchedFolderProblem.uploadNotAllowed),
    );
    instance.keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'read'});
    await start(tester);
    await _scrollTo(tester, find.text('Scans'));

    expect(find.text('Scans'), findsOneWidget);
    expect(find.text('Add Watched Folder'), findsNothing);
  });
}
