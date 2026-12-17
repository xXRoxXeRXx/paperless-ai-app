import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/upload/upload_queue_store.dart';
import 'package:paperless_ai/features/upload/presentation/upload_controller.dart';
import 'package:paperless_ai/features/watched_folders/presentation/watched_folders_controller.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_folder_access.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/fake_preference_store.dart';
import '../../support/fake_watched_folder_store.dart';
import '../../support/test_container.dart';

String _sha(String content) => sha256.convert(utf8.encode(content)).toString();

/// Waits until [done] holds, for at most five seconds.
Future<void> _eventually(bool Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!done() && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

const _letter = '%PDF-1.4 Letter';
const _invoice = '%PDF-1.4 Invoice';
const _receipt = '%PDF-1.4 Receipt';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeFolderAccess device;
  late FakeWatchedFolderStore store;
  late FakePreferenceStore preferences;

  setUp(() {
    device = FakeFolderAccess();
    store = FakeWatchedFolderStore();
    preferences = FakePreferenceStore();
  });

  Future<ProviderContainer> connect({
    FakeInstance? instance,
    FakeNgxInstance? ngx,
    FakeCredentialStore? credentials,
  }) async {
    final container = testContainer(
      httpAdapter: ngx ?? instance ?? FakeInstance(),
      store:
          credentials ??
          FakeCredentialStore(
            ngx == null
                ? fakeInstanceCredentials
                : Credentials(
                    url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
                    apiKey: FakeNgxInstance.validToken,
                    instanceType: InstanceType.paperlessNgx,
                  ),
          ),
      folders: device,
      watchedFolders: store,
      preferences: preferences,
    );
    await container.read(connectionControllerProvider.future);
    await container.read(capabilitiesProvider.future);
    return container;
  }

  WatchedFolderSync sync(ProviderContainer c) =>
      c.read(watchedFolderSyncProvider);

  List<UploadItem> items(ProviderContainer c) =>
      c.read(uploadControllerProvider).items;

  /// Waits until the queue holds [count] items and none is still waiting
  /// or sending.
  Future<void> settle(ProviderContainer c, int count) => _eventually(
    () =>
        items(c).length == count &&
        items(c).every(
          (i) =>
              i.stage != UploadStage.waiting && i.stage != UploadStage.sending,
        ),
  );

  /// Picks the folder [uri] and watches it.
  Future<WatchedFolder> add(
    ProviderContainer c,
    String uri, {
    bool uploadExisting = true,
  }) async {
    device.nextPick = uri;
    final picked = (await device.pick())!;
    return sync(c).add(picked, uploadExisting: uploadExisting);
  }

  group('adding a Watched Folder', () {
    test('counts the files of types the app uploads at any depth, hidden '
        'ones left out', () async {
      final c = await connect();
      final uri = device.addFolder('Scans', {
        'Letter.pdf': _letter,
        '2026/12/Invoice.pdf': _invoice,
        '2026/12/17/deep/Photo.jpg': 'jpg',
        '.hidden.pdf': 'hidden',
        '.thumbnails/Thumb.png': 'thumb',
        'notes.xyz': 'unsupported',
        'tool.exe': 'unsupported',
      });
      device.nextPick = uri;

      expect(await sync(c).countFiles((await device.pick())!), 3);
    });

    test('with confirmation uploads the files already in it, from every '
        'subfolder, with their origin', () async {
      final instance = FakeInstance();
      final c = await connect(instance: instance);
      final uri = device.addFolder('Scans', {
        'Letter.pdf': _letter,
        '2026/12/Invoice.pdf': _invoice,
        '.trash/Old.pdf': 'old',
        'readme.xyz': 'skip',
      });

      final folder = await add(c, uri);
      await settle(c, 2);

      expect(instance.uploads.map((u) => u.fileName).toSet(), {
        'Letter.pdf',
        'Invoice.pdf',
      });
      expect(items(c).map((i) => i.origin?.folderName).toSet(), {'Scans'});
      expect(items(c).map((i) => i.origin?.folderId).toSet(), {folder.id});
      expect(store.state.uploaded, {_sha(_letter), _sha(_invoice)});
      expect(store.state.byId(folder.id)!.lastSyncedAt, isNotNull);
    });

    test('without confirmation skips the files already in it for good and '
        'uploads only files added later', () async {
      final instance = FakeInstance();
      final c = await connect(instance: instance);
      final uri = device.addFolder('Scans', {
        'Letter.pdf': _letter,
        'sub/Invoice.pdf': _invoice,
      });

      final folder = await add(c, uri, uploadExisting: false);
      expect(instance.uploads, isEmpty);
      expect(items(c), isEmpty);

      device.write(uri, 'New/Receipt.pdf', _receipt);
      final result = await sync(c).sync(folderId: folder.id);
      await settle(c, 1);

      expect(result.queued, 1);
      expect(instance.uploads.single.fileName, 'Receipt.pdf');
    });

    test('a folder watched already is not added twice', () async {
      final c = await connect();
      final uri = device.addFolder('Scans', {'Letter.pdf': _letter});

      final first = await add(c, uri);
      final second = await add(c, uri);

      expect(second.id, first.id);
      expect(store.state.folders, hasLength(1));
    });
  });

  group('Sync now', () {
    test('uploads only new files and reads unchanged files no more', () async {
      final instance = FakeInstance();
      final c = await connect(instance: instance);
      final uri = device.addFolder('Scans', {'Letter.pdf': _letter});
      final folder = await add(c, uri);
      await settle(c, 1);
      final reads = Map.of(device.reads);

      device.write(uri, 'Invoice.pdf', _invoice);
      final result = await sync(c).sync(folderId: folder.id);
      await settle(c, 2);

      expect(result.queued, 1);
      expect(instance.uploads.map((u) => u.fileName), [
        'Letter.pdf',
        'Invoice.pdf',
      ]);
      // Letter.pdf was hashed once and sent once; it is not read again.
      final letterUri = '$uri/document/Letter.pdf';
      expect(device.reads[letterUri], reads[letterUri]);
    });

    test('a moved or renamed file is not uploaded again', () async {
      final instance = FakeInstance();
      final c = await connect(instance: instance);
      final uri = device.addFolder('Scans', {'Letter.pdf': _letter});
      final folder = await add(c, uri);
      await settle(c, 1);

      device.move(uri, 'Letter.pdf', 'Archive/2026/Letter from bank.pdf');
      final result = await sync(c).sync(folderId: folder.id);

      expect(result.queued, 0);
      expect(instance.uploads, hasLength(1));
    });

    test(
      'a file whose content changed is uploaded as a new Document',
      () async {
        final instance = FakeInstance();
        final c = await connect(instance: instance);
        final uri = device.addFolder('Scans', {'Letter.pdf': _letter});
        final folder = await add(c, uri);
        await settle(c, 1);
        final before = instance.documents.length;

        device.write(uri, 'Letter.pdf', '$_letter, signed');
        final result = await sync(c).sync(folderId: folder.id);
        await settle(c, 2);

        expect(result.queued, 1);
        expect(instance.uploads, hasLength(2));
        expect(instance.documents.length, before + 1);
      },
    );

    test('a file whose Document was deleted on the Instance is not uploaded '
        'again', () async {
      final instance = FakeInstance();
      final c = await connect(instance: instance);
      final uri = device.addFolder('Scans', {'Letter.pdf': _letter});
      final folder = await add(c, uri);
      await settle(c, 1);
      final stored = items(c).single.storedDocumentId!;

      instance.documents.removeWhere((d) => d.id == stored);
      final result = await sync(c).sync(folderId: folder.id);

      expect(result.queued, 0);
      expect(instance.uploads, hasLength(1));
    });

    test('the same file in two Watched Folders of the Account is uploaded '
        'once', () async {
      final instance = FakeInstance();
      final c = await connect(instance: instance);
      final scans = device.addFolder('Scans', {'Letter.pdf': _letter});
      final downloads = device.addFolder('Download', {
        'Letter (1).pdf': _letter,
        'Invoice.pdf': _invoice,
      });

      await add(c, scans);
      await add(c, downloads);
      await settle(c, 2);

      expect(instance.uploads.map((u) => u.fileName), [
        'Letter.pdf',
        'Invoice.pdf',
      ]);
    });

    test('a file still in the queue is not queued a second time', () async {
      final instance = FakeInstance()
        ..uploadOutcome = (_) => FakeUploadOutcome.failed;
      final c = await connect(instance: instance);
      final uri = device.addFolder('Scans', {'Letter.pdf': _letter});
      final folder = await add(c, uri);
      await settle(c, 1);
      expect(items(c).single.stage, UploadStage.failed);
      expect(store.state.uploaded, isEmpty);

      final result = await sync(c).sync(folderId: folder.id);

      expect(result.queued, 0);
      expect(items(c), hasLength(1));
    });

    test('a duplicate the Instance reports enters the upload record', () async {
      final instance = FakeInstance()
        ..uploadOutcome = (_) => FakeUploadOutcome.duplicate;
      final c = await connect(instance: instance);
      final uri = device.addFolder('Scans', {'Letter.pdf': _letter});

      await add(c, uri);
      await settle(c, 1);

      expect(items(c).single.stage, UploadStage.duplicate);
      expect(store.state.uploaded, {_sha(_letter)});
    });

    test('a folder that can no longer be read is reported and keeps its '
        'files', () async {
      final c = await connect();
      final uri = device.addFolder('Scans', {'Letter.pdf': _letter});
      final folder = await add(c, uri, uploadExisting: false);

      device.revoke(uri);
      final result = await sync(c).sync(folderId: folder.id);

      expect(result.unreachable, {folder.id});
      expect(result.queued, 0);
      expect(store.state.byId(folder.id), isNotNull);
    });

    test('never changes, moves or deletes the files in the folder', () async {
      final c = await connect();
      final uri = device.addFolder('Scans', {
        'Letter.pdf': _letter,
        'sub/Invoice.pdf': _invoice,
      });

      await add(c, uri);
      await settle(c, 2);

      expect(device.trees[uri]!.keys, ['Letter.pdf', 'sub/Invoice.pdf']);
      expect(utf8.decode(device.trees[uri]!['Letter.pdf']!.bytes), _letter);
    });

    test(
      'on Paperless-ngx uploads to the Instance and records what it took',
      () async {
        final ngx = FakeNgxInstance();
        final c = await connect(ngx: ngx);
        final uri = device.addFolder('Scans', {
          'Letter.pdf': _letter,
          'sub/Invoice.pdf': _invoice,
        });

        await add(c, uri);
        await settle(c, 2);

        expect(ngx.uploads.map((u) => u.fileName).toSet(), {
          'Letter.pdf',
          'Invoice.pdf',
        });
        expect(store.state.uploaded, {_sha(_letter), _sha(_invoice)});
      },
    );
  });

  group('removing a Watched Folder', () {
    test(
      'and adding it again uploads nothing the Account already uploaded',
      () async {
        final instance = FakeInstance();
        final c = await connect(instance: instance);
        final uri = device.addFolder('Scans', {'Letter.pdf': _letter});
        final folder = await add(c, uri);
        await settle(c, 1);

        await sync(c).remove(folder.id);
        expect(store.state.folders, isEmpty);
        expect(store.state.pathCache, isEmpty);
        expect(device.released, [uri]);

        await add(c, uri);

        expect(instance.uploads, hasLength(1));
        expect(items(c), hasLength(1));
      },
    );
  });

  test('a queued file keeps its Watched Folder across a restart', () async {
    final instance = FakeInstance()
      ..uploadOutcome = (_) => FakeUploadOutcome.failed;
    final c = await connect(instance: instance);
    final uri = device.addFolder('Scans', {'Letter.pdf': _letter});
    await add(c, uri);
    await settle(c, 1);
    await _eventually(
      () => preferences.values.values.any((v) => '$v'.contains('origin')),
    );

    final persisted = await UploadQueueStore(preferences).read();

    expect(
      persisted.single.origin,
      isA<UploadOrigin>()
          .having((o) => o.folderName, 'folderName', 'Scans')
          .having((o) => o.sha256, 'sha256', _sha(_letter)),
    );
  });

  test('signing out deletes the Account\'s Watched Folders, upload record '
      'and path cache, and gives up the folder access', () async {
    final c = await connect();
    final uri = device.addFolder('Scans', {'Letter.pdf': _letter});
    await add(c, uri, uploadExisting: false);
    expect(store.state.uploaded, isNotEmpty);

    await c.read(connectionControllerProvider.notifier).disconnect();

    expect(store.raw, isNull);
    expect(device.released, [uri]);
  });
}
