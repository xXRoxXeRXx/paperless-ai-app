import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/upload/upload_queue_store.dart';
import 'package:paperless_ai/features/upload/data/device_tag_upload.dart';
import 'package:paperless_ai/features/upload/presentation/upload_controller.dart';
import 'package:paperless_ai/features/watched_folders/background/watched_folder_run.dart';
import 'package:paperless_ai/features/watched_folders/data/device_tag_setup.dart';
import 'package:paperless_ai/features/watched_folders/presentation/watched_folders_controller.dart';
import 'package:paperless_ai/l10n/generated/app_localizations_en.dart';

import '../../support/fake_account_stores.dart';
import '../../support/fake_app_locks.dart';
import '../../support/fake_background.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_folder_access.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/fake_watched_folder_store.dart';
import '../../support/test_container.dart';

/// Waits until [done] holds, for at most five seconds.
Future<void> _eventually(bool Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!done() && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

final _ngxCredentials = Credentials(
  url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
  apiKey: FakeNgxInstance.validToken,
  instanceType: InstanceType.paperlessNgx,
);

/// Every upload from a Watched Folder whose device tag is on carries the
/// tag: Paperless-AI by name, Paperless-ngx by the id the app set up.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeFolderAccess device;
  late FakeAccountStores stores;

  setUp(() {
    device = FakeFolderAccess();
    stores = FakeAccountStores();
  });

  Future<void> watch(String accountId, {DeviceTag? tag}) async {
    final uri = device.addFolder('Scans', {'Letter.pdf': '%PDF letter'});
    device.granted.add(uri);
    await stores
        .watchedFoldersOf(accountId)
        .update(
          (s) => s.copyWith(
            folders: [
              WatchedFolder(
                id: 'scans',
                uri: uri,
                name: 'Scans',
                deviceTag: tag,
              ),
            ],
          ),
        );
  }

  WatchedFolder folder() =>
      stores.watchedFoldersOf('anna').state.folders.single;

  group('in the background run on Paperless-AI', () {
    late FakeInstance instance;
    late ProviderContainer c;

    setUp(() {
      instance = FakeInstance();
      c = testContainer(
        instance: instance,
        store: FakeCredentialStore()
          ..accounts = AccountList(
            accounts: [
              Account(id: 'anna', credentials: fakeInstanceCredentials),
            ],
            activeId: 'anna',
          ),
        folders: device,
        accountStores: stores,
      );
    });

    Future<void> run() => WatchedFolderRun(c, l10n: AppLocalizationsEn()).run();

    test('sends the tag by name; the Instance makes it', () async {
      await watch('anna', tag: const DeviceTag(name: 'Pixel 8'));

      await run();

      expect(instance.uploads.single.fields['tags'], ['Pixel 8']);
      expect(instance.tags.map((t) => t.name), contains('Pixel 8'));
    });

    test('sends no tag while the option is off', () async {
      await watch('anna');

      await run();

      expect(instance.uploads.single.fields['tags'], isNull);
    });
  });

  group('in the background run on Paperless-ngx', () {
    late FakeNgxInstance ngx;
    late ProviderContainer c;

    setUp(() {
      ngx = FakeNgxInstance()
        ..tags = [const FakeNgxItem(id: 41, name: 'Pixel 8')];
      c = testContainer(
        httpAdapter: ngx,
        store: FakeCredentialStore()
          ..accounts = AccountList(
            accounts: [Account(id: 'anna', credentials: _ngxCredentials)],
            activeId: 'anna',
          ),
        folders: device,
        accountStores: stores,
      );
    });

    Future<void> run() => WatchedFolderRun(c, l10n: AppLocalizationsEn()).run();

    test('sends the tag by its id', () async {
      await watch('anna', tag: const DeviceTag(name: 'Pixel 8', id: 41));

      await run();

      expect(ngx.uploads.single.fields['tags'], ['41']);
    });

    test('a deleted tag: the file is uploaded without it, the folder says '
        'so, and the tag is not made again', () async {
      await watch('anna', tag: const DeviceTag(name: 'Pixel 8', id: 41));
      ngx.tags = const [];

      await run();

      expect(ngx.uploads.single.fields['tags'], isNull);
      expect(folder().deviceTag!.missing, isTrue);
      expect(ngx.created['/api/tags/'], isNull);

      device.write('content://tree/Scans', 'Invoice.pdf', '%PDF invoice');
      await run();

      expect(ngx.uploads, hasLength(2));
      expect(ngx.uploads.last.fields['tags'], isNull);
      expect(ngx.created['/api/tags/'], isNull);
    });

    test('a deleted tag that cannot be marked missing does not keep the '
        'file from being uploaded', () async {
      const tag = DeviceTag(name: 'Pixel 8', id: 41);
      await watch('anna', tag: tag);
      ngx.tags = const [];
      stores.watchedFoldersOf('anna').updateError = lockUnavailable;
      final repository = AccountUploadRepository(
        _ngxCredentials,
        c.read(instanceClientFactoryProvider),
      );
      addTearDown(repository.close);

      await uploadWithDeviceTag(
        repository,
        UploadFile.fromBytes(
          Uint8List.fromList('%PDF letter'.codeUnits),
          name: 'Letter.pdf',
        ),
        origin: const UploadOrigin(
          folderId: 'scans',
          folderName: 'Scans',
          sha256: 'abc',
        ),
        folders: stores.watchedFoldersOf('anna'),
        idempotencyKey: 'key',
      );

      expect(ngx.uploads.single.fields['tags'], isNull);
      expect(folder().deviceTag!.missing, isFalse);
    });
  });

  group('the upload repository', () {
    Future<UploadResult> upload(
      ProviderContainer c,
      Credentials credentials,
      List<UploadTag> tags,
    ) async {
      final repository = AccountUploadRepository(
        credentials,
        c.read(instanceClientFactoryProvider),
      );
      addTearDown(repository.close);
      return repository.upload(
        UploadFile.fromBytes(
          Uint8List.fromList('%PDF tagged'.codeUnits),
          name: 'Tagged.pdf',
        ),
        idempotencyKey: 'key-tagged',
        tags: tags,
      );
    }

    test('sends Paperless-AI tag names comma-separated', () async {
      final instance = FakeInstance();
      final c = testContainer(instance: instance);

      await upload(c, fakeInstanceCredentials, const [
        UploadTag(name: 'Pixel 8'),
        UploadTag(name: 'Scans'),
      ]);

      expect(instance.uploads.single.fields['tags'], ['Pixel 8,Scans']);
      final document = instance.documents.last;
      final names = {
        for (final t in instance.tags)
          if (document.tags.contains(t.id)) t.name,
      };
      expect(names, {'Pixel 8', 'Scans'});
    });

    test('a comma in a Paperless-AI tag name does not split it into two '
        'tags', () async {
      final instance = FakeInstance();
      final c = testContainer(instance: instance);

      await upload(c, fakeInstanceCredentials, const [
        UploadTag(name: 'Pixel 8, Office'),
      ]);

      expect(instance.uploads.single.fields['tags'], ['Pixel 8 Office']);
    });

    test('sends Paperless-ngx tag ids as repeated fields, leaving out a tag '
        'without one', () async {
      final ngx = FakeNgxInstance()
        ..tags = [
          const FakeNgxItem(id: 41, name: 'Pixel 8'),
          const FakeNgxItem(id: 42, name: 'Scans'),
        ];
      final c = testContainer(httpAdapter: ngx);

      await upload(c, _ngxCredentials, const [
        UploadTag(name: 'Pixel 8', id: 41),
        UploadTag(name: 'Scans', id: 42),
        UploadTag(name: 'Unknown'),
      ]);

      expect(ngx.uploads.single.fields['tags'], ['41', '42']);
    });
  });

  group('in the app', () {
    test('a file the user chose carries no tag', () async {
      final instance = FakeInstance();
      final watched = FakeWatchedFolderStore();
      final c = testContainer(
        instance: instance,
        store: FakeCredentialStore(fakeInstanceCredentials),
        folders: device,
        watchedFolders: watched,
      );
      await c.read(connectionControllerProvider.future);
      await c.read(capabilitiesProvider.future);
      final uri = device.nextPick = device.addFolder('Scans');
      await c
          .read(watchedFoldersProvider.notifier)
          .add(
            (await device.pick())!,
            uploadExisting: false,
            deviceTag: const DeviceTag(name: 'Pixel 8'),
          );
      expect(uri, isNotEmpty);

      await c.read(uploadControllerProvider.notifier).enqueue([
        UploadFile.fromBytes(
          Uint8List.fromList('%PDF chosen'.codeUnits),
          name: 'Chosen.pdf',
        ),
      ]);
      await _eventually(() => instance.uploads.isNotEmpty);

      expect(instance.uploads.single.fields['tags'], isNull);
    });

    test(
      'a file from a tagged folder sent by the app carries the tag',
      () async {
        final instance = FakeInstance();
        final watched = FakeWatchedFolderStore();
        final c = testContainer(
          instance: instance,
          store: FakeCredentialStore(fakeInstanceCredentials),
          folders: device,
          watchedFolders: watched,
        );
        await c.read(connectionControllerProvider.future);
        await c.read(capabilitiesProvider.future);
        device.nextPick = device.addFolder('Scans', {'Letter.pdf': '%PDF a'});

        await c
            .read(watchedFoldersProvider.notifier)
            .add(
              (await device.pick())!,
              uploadExisting: true,
              deviceTag: const DeviceTag(name: 'Pixel 8'),
            );
        await _eventually(() => instance.uploads.isNotEmpty);

        expect(instance.uploads.single.fields['tags'], ['Pixel 8']);
      },
    );
  });

  test(
    'when the app finds the tag gone, the folder list says so at once',
    () async {
      final ngx = FakeNgxInstance()
        ..tags = [const FakeNgxItem(id: 41, name: 'Pixel 8')];
      final c = testContainer(
        httpAdapter: ngx,
        store: FakeCredentialStore(_ngxCredentials),
        folders: device,
        watchedFolders: FakeWatchedFolderStore(),
      );
      await c.read(connectionControllerProvider.future);
      await c.read(capabilitiesProvider.future);
      c.listen(watchedFoldersProvider, (_, _) {});
      final uri = device.nextPick = device.addFolder('Scans');
      final added = await c
          .read(watchedFoldersProvider.notifier)
          .add(
            (await device.pick())!,
            uploadExisting: false,
            deviceTag: const DeviceTag(name: 'Pixel 8', id: 41),
          );
      ngx.tags = const [];
      device.write(uri, 'Letter.pdf', '%PDF letter');

      await c.read(watchedFoldersProvider.notifier).syncNow(added.id);
      await _eventually(
        () =>
            c.read(watchedFoldersProvider).value?.single.deviceTag?.missing ??
            false,
      );

      expect(ngx.uploads.single.fields['tags'], isNull);
      expect(
        c.read(watchedFoldersProvider).value!.single.deviceTag!.missing,
        isTrue,
      );
    },
  );

  group('setting the tag up', () {
    Future<ProviderContainer> connectNgx(FakeNgxInstance ngx) async {
      final c = testContainer(
        httpAdapter: ngx,
        store: FakeCredentialStore(_ngxCredentials),
        folders: device,
        watchedFolders: FakeWatchedFolderStore(),
      );
      await c.read(connectionControllerProvider.future);
      await c.read(capabilitiesProvider.future);
      return c;
    }

    WatchedFoldersController controller(ProviderContainer c) =>
        c.read(watchedFoldersProvider.notifier);

    test('Paperless-AI needs nothing beforehand', () async {
      final instance = FakeInstance();
      final c = testContainer(
        instance: instance,
        store: FakeCredentialStore(fakeInstanceCredentials),
      );
      await c.read(connectionControllerProvider.future);
      await c.read(capabilitiesProvider.future);
      final before = instance.tags.length;

      final result = await controller(c).setUpDeviceTag(' Pixel 8 ');

      expect(
        result,
        isA<DeviceTagReady>().having(
          (r) => r.tag,
          'tag',
          const DeviceTag(name: 'Pixel 8'),
        ),
      );
      expect(instance.tags, hasLength(before));
    });

    test('on Paperless-AI, a comma in the name becomes a space: the tag the '
        'folder shows is the one made', () async {
      final c = testContainer(
        instance: FakeInstance(),
        store: FakeCredentialStore(fakeInstanceCredentials),
      );
      await c.read(connectionControllerProvider.future);
      await c.read(capabilitiesProvider.future);

      final result = await controller(c).setUpDeviceTag('Pixel 8, Office');

      expect(
        result,
        isA<DeviceTagReady>().having(
          (r) => r.tag,
          'tag',
          const DeviceTag(name: 'Pixel 8 Office'),
        ),
      );
    });

    test('Paperless-ngx reuses a tag of that name, case ignored', () async {
      final ngx = FakeNgxInstance()
        ..tags = [const FakeNgxItem(id: 41, name: 'pixel 8')];
      final c = await connectNgx(ngx);

      final result = await controller(c).setUpDeviceTag('Pixel 8');

      expect((result as DeviceTagReady).tag.id, 41);
      expect(ngx.created['/api/tags/'], isNull);
    });

    test(
      'Paperless-ngx makes a missing tag that matches nothing else',
      () async {
        final ngx = FakeNgxInstance()..tags = [];
        final c = await connectNgx(ngx);

        final result = await controller(c).setUpDeviceTag('Pixel 8');

        final made = ngx.tags.single;
        expect(
          (result as DeviceTagReady).tag,
          DeviceTag(name: 'Pixel 8', id: made.id),
        );
        expect(ngx.created['/api/tags/']!.single, {
          'name': 'Pixel 8',
          'matching_algorithm': PaperlessNgxDeviceTagSetup.noMatching,
        });
      },
    );

    test('Paperless-ngx without add_tag and without the tag: not '
        'allowed', () async {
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
      )..tags = [];
      final c = await connectNgx(ngx);

      expect(controller(c).canAddDeviceTags, isFalse);
      expect(
        await controller(c).setUpDeviceTag('Pixel 8'),
        isA<DeviceTagNotAllowed>(),
      );
      expect(ngx.created['/api/tags/'], isNull);
    });

    test('the suggested name is the device name, else the model', () async {
      final state = FakeDeviceState(name: 'Alex’s phone');
      var c = testContainer(device: state, deviceName: 'Pixel 8');
      expect(
        await c.read(suggestedDeviceTagNameProvider.future),
        'Alex’s phone',
      );

      c = testContainer(device: FakeDeviceState(), deviceName: 'Pixel 8');
      expect(await c.read(suggestedDeviceTagNameProvider.future), 'Pixel 8');
    });
  });
}
