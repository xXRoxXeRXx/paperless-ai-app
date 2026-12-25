import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/clock/now.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/upload/folder_access.dart';
import 'package:paperless_ai/core/upload/upload_library_store.dart';
import 'package:paperless_ai/core/upload/upload_queue_store.dart';
import 'package:paperless_ai/features/upload/presentation/upload_controller.dart';
import 'package:paperless_ai/features/watched_folders/presentation/watched_folders_controller.dart';

import '../../support/fake_account_stores.dart';
import '../../support/fake_background.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_folder_access.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/fake_preference_store.dart';
import '../../support/fake_upload_staging_store.dart';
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
  late FakeBackgroundScheduler scheduler;

  setUp(() {
    scheduler = FakeBackgroundScheduler();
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
      scheduler: scheduler,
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

    test('files declined while adding are not uploaded when the app is '
        'killed before it read them', () async {
      final uri = device.addFolder('Scans', {
        'Letter.pdf': _letter,
        'sub/Invoice.pdf': _invoice,
      });
      device.holdRead = Completer<void>();
      unawaited(add(await connect(), uri, uploadExisting: false));
      await device.readHeld.future;

      // The app starts again with what the device kept.
      store = FakeWatchedFolderStore()..raw = store.raw;
      device.holdRead = null;
      final instance = FakeInstance();
      final c = await connect(instance: instance);
      expect(store.state.uploaded, isEmpty);
      // Moved before it was ever read.
      device.move(uri, 'sub/Invoice.pdf', 'Archive/Invoice 1.pdf');
      device.write(uri, 'Receipt.pdf', _receipt);
      final result = await sync(c).sync();
      await settle(c, 1);

      expect(result.queued, 1);
      expect(instance.uploads.single.fileName, 'Receipt.pdf');
      expect(store.state.uploaded, {
        _sha(_letter),
        _sha(_invoice),
        _sha(_receipt),
      });
      expect(store.state.declined, isEmpty);
    });

    test('a declined file that could not be read while adding is not '
        'uploaded once it can be', () async {
      final instance = FakeInstance();
      final c = await connect(instance: instance);
      final uri = device.addFolder('Scans', {
        'Letter.pdf': _letter,
        'Invoice.pdf': _invoice,
      });
      device.unreadable.add('$uri/document/Invoice.pdf');
      final folder = await add(c, uri, uploadExisting: false);
      expect(store.state.uploaded, {_sha(_letter)});
      // Still not readable: it stays declined.
      await sync(c).sync(folderId: folder.id);

      device.unreadable.clear();
      final result = await sync(c).sync(folderId: folder.id);

      expect(result.queued, 0);
      expect(instance.uploads, isEmpty);
      expect(store.state.uploaded, {_sha(_letter), _sha(_invoice)});
    });

    test('a declined file whose content changed before it could be read is '
        'uploaded', () async {
      final instance = FakeInstance();
      final c = await connect(instance: instance);
      final uri = device.addFolder('Scans', {'Letter.pdf': _letter});
      device.unreadable.add('$uri/document/Letter.pdf');
      final folder = await add(c, uri, uploadExisting: false);

      device.unreadable.clear();
      device.write(uri, 'Letter.pdf', '$_letter, signed');
      final result = await sync(c).sync(folderId: folder.id);
      await settle(c, 1);

      expect(result.queued, 1);
      expect(instance.uploads, hasLength(1));
    });

    test('a copy of a declined file in a folder added earlier is not '
        'uploaded', () async {
      final instance = FakeInstance();
      final c = await connect(instance: instance);
      final first = device.addFolder('Inbox');
      await add(c, first);
      final uri = device.addFolder('Scans', {'Letter.pdf': _letter});
      device.unreadable.add('$uri/document/Letter.pdf');
      await add(c, uri, uploadExisting: false);

      device.unreadable.clear();
      device.write(first, 'Copy.pdf', _letter);
      final result = await sync(c).sync();

      expect(result.queued, 0);
      expect(instance.uploads, isEmpty);
      expect(store.state.uploaded, {_sha(_letter)});
    });

    test('removing a folder forgets its declined files', () async {
      final c = await connect();
      final uri = device.addFolder('Scans', {'Letter.pdf': _letter});
      device.unreadable.add('$uri/document/Letter.pdf');
      final folder = await add(c, uri, uploadExisting: false);
      expect(store.state.declined.keys, [folder.id]);

      await sync(c).remove(folder.id);

      expect(store.state.declined, isEmpty);
    });

    for (final uploadExisting in [true, false]) {
      test('a folder that cannot be listed is not added and its access is '
          'given up (uploadExisting: $uploadExisting)', () async {
        final c = await connect();
        final uri = device.addFolder('Scans', {'Letter.pdf': _letter});
        device.nextPick = uri;
        final picked = (await device.pick())!;
        device.revoke(uri);

        await expectLater(
          sync(c).add(picked, uploadExisting: uploadExisting),
          throwsA(isA<FolderNotReachable>()),
        );

        expect(store.state.folders, isEmpty);
        expect(device.released, [uri]);
      });
    }

    test('a record of an earlier version, without declined files, stays '
        'readable', () {
      store.raw =
          '{"folders":[{"id":"abc","uri":"content://tree/Scans",'
          '"name":"Scans"}],"uploaded":["hash"],'
          '"pathCache":{"abc":{"Letter.pdf":[5,1,"hash"]}}}';

      expect(store.state.folders.single.name, 'Scans');
      expect(store.state.uploaded, {'hash'});
      expect(store.state.pathCache['abc']!.keys, ['Letter.pdf']);
      expect(store.state.declined, isEmpty);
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

    test('a file rewritten with the same size is read again when its '
        'folder gives no modification time', () async {
      final instance = FakeInstance();
      final c = await connect(instance: instance);
      final uri = device.addFolder('Scans');
      device.trees[uri]!['Letter.pdf'] = FakeFolderFile(
        utf8.encode('%PDF-1.4 AAAA'),
        lastModified: 0,
      );
      final folder = await add(c, uri);
      await settle(c, 1);

      device.trees[uri]!['Letter.pdf'] = FakeFolderFile(
        utf8.encode('%PDF-1.4 BBBB'),
        lastModified: 0,
      );
      final result = await sync(c).sync(folderId: folder.id);
      await settle(c, 2);

      expect(result.queued, 1);
      expect(instance.uploads, hasLength(2));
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

  group('the Library of a Watched Folder', () {
    FakeInstance withLibraries() => FakeInstance()
      ..libraries = const [
        FakeLibrary(id: 1, name: 'Home', role: 'editor'),
        FakeLibrary(id: 2, name: 'Company', role: 'editor'),
      ];

    test(
      'a folder with its own Library queues its files with it, under the '
      'name the Instance gives it now; the others follow the Account',
      () async {
        final instance = withLibraries();
        final c = await connect(instance: instance);
        await c
            .read(uploadLibraryProvider.notifier)
            .select(const UploadLibrary(id: 1, name: 'Home'));
        final scans = await add(
          c,
          device.addFolder('Scans'),
          uploadExisting: false,
        );
        final photos = await add(
          c,
          device.addFolder('Photos'),
          uploadExisting: false,
        );
        await sync(c)
            .setLibrary(scans.id, const UploadLibrary(id: 2, name: 'Firm'));

        device.write(scans.uri, 'Letter.pdf', _letter);
        device.write(photos.uri, 'Receipt.pdf', _receipt);
        await sync(c).sync();
        await settle(c, 2);

        final byName = {for (final i in items(c)) i.fileName: i};
        expect(byName['Letter.pdf']!.library?.name, 'Company');
        expect(byName['Receipt.pdf']!.library?.name, 'Home');
        final byFile = {for (final u in instance.uploads) u.fileName: u};
        expect(byFile['Letter.pdf']!.fields['libraryId'], ['2']);
        expect(byFile['Receipt.pdf']!.fields['libraryId'], ['1']);
      },
    );

    test('setting it keeps it on the folder and clears the notice that it '
        'was gone; null follows the Account again', () async {
      final c = await connect(instance: withLibraries());
      final folder = await add(c, device.addFolder('Scans'));
      await store.update(
        (s) => s.updateFolder(
          folder.id,
          (f) => f.copyWith(
            library: const UploadLibrary(id: 9, name: 'Old'),
            libraryAlerted: true,
          ),
        ),
      );

      await sync(c)
          .setLibrary(folder.id, const UploadLibrary(id: 2, name: 'Company'));
      var kept = (await sync(c).folders()).single;
      expect(kept.library, const UploadLibrary(id: 2, name: 'Company'));
      expect(kept.libraryAlerted, isFalse);

      await sync(c).setLibrary(folder.id, null);
      kept = (await sync(c).folders()).single;
      expect(kept.library, isNull);
    });

    test('a Library changed while a sync reads the files is the one its '
        'files are queued with', () async {
      final instance = withLibraries();
      final c = await connect(instance: instance);
      final folder = await add(
        c,
        device.addFolder('Scans'),
        uploadExisting: false,
      );
      await sync(c)
          .setLibrary(folder.id, const UploadLibrary(id: 1, name: 'Home'));
      device.write(folder.uri, 'Letter.pdf', _letter);
      device.holdRead = Completer<void>();

      final syncing = sync(c).sync();
      await device.readHeld.future;
      await sync(c)
          .setLibrary(folder.id, const UploadLibrary(id: 2, name: 'Company'));
      device.holdRead!.complete();
      await syncing;
      await settle(c, 1);

      expect(items(c).single.library?.id, 2);
      expect(instance.uploads.single.fields['libraryId'], ['2']);
    });

    test('a file the app sends into the folder\'s Library lets a later loss '
        'be told again', () async {
      final instance = withLibraries();
      final c = await connect(instance: instance);
      final folder = await add(
        c,
        device.addFolder('Scans'),
        uploadExisting: false,
      );
      await store.update(
        (s) => s.updateFolder(
          folder.id,
          (f) => f.copyWith(
            library: const UploadLibrary(id: 2, name: 'Company'),
            libraryAlerted: true,
          ),
        ),
      );

      device.write(folder.uri, 'Letter.pdf', _letter);
      await sync(c).sync();
      await settle(c, 1);
      await _eventually(() => !store.state.folders.single.libraryAlerted);

      expect(store.state.folders.single.libraryAlerted, isFalse);
    });

    test('it is kept across a restart', () {
      const folder = WatchedFolder(
        id: 'scans',
        uri: 'content://scans',
        name: 'Scans',
        library: UploadLibrary(id: 2, name: 'Company'),
        libraryAlerted: true,
      );
      final read = WatchedFolder.tryParse(
        jsonDecode(jsonEncode(folder.toJson())),
      )!;
      expect(read.library, folder.library);
      expect(read.libraryAlerted, isTrue);
      final plain = WatchedFolder.tryParse(
        jsonDecode(
          jsonEncode(
            folder.copyWith(clearLibrary: true, libraryAlerted: false).toJson(),
          ),
        ),
      )!;
      expect(plain.library, isNull);
      expect(plain.libraryAlerted, isFalse);
    });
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

  group('with several Accounts', () {
    const otherKey = 'pai_ffff0000_0therS3cret0therS3cret0';
    final active = Account(id: 'active', credentials: fakeInstanceCredentials);
    final other = Account(
      id: 'other',
      credentials: Credentials(
        url: InstanceUrl.parse(FakeInstance.baseUrl),
        apiKey: otherKey,
      ),
    );

    late FakeInstance instance;

    setUp(() {
      instance = FakeInstance(
        keys: {
          FakeInstance.validKey: const FakeApiKey(),
          otherKey: const FakeApiKey(),
        },
      );
    });

    Future<(ProviderContainer, FakeAccountStores)> twoAccounts(
      String uri,
    ) async {
      final stores = FakeAccountStores();
      await stores
          .watchedFoldersOf('other')
          .update(
            (s) => s.copyWith(
              folders: [WatchedFolder(id: 'theirs', uri: uri, name: 'Scans')],
            ),
          );
      final container = testContainer(
        instance: instance,
        store: FakeCredentialStore()
          ..accounts = AccountList(
            accounts: [active, other],
            activeId: active.id,
          ),
        folders: device,
        accountStores: stores,
      );
      await container.read(connectionControllerProvider.future);
      await container.read(capabilitiesProvider.future);
      return (container, stores);
    }

    test(
      'removing a folder another Account also watches keeps the access',
      () async {
        final uri = device.addFolder('Scans', {'Letter.pdf': _letter});
        final (c, _) = await twoAccounts(uri);
        final folder = await add(c, uri, uploadExisting: false);

        await sync(c).remove(folder.id);

        expect(device.released, isEmpty);
        expect(device.granted, contains(uri));
      },
    );

    test(
      'signing out of one Account keeps the access the other still uses',
      () async {
        final uri = device.addFolder('Scans', {'Letter.pdf': _letter});
        final (c, stores) = await twoAccounts(uri);
        await add(c, uri, uploadExisting: false);

        await c.read(connectionControllerProvider.notifier).disconnect();

        expect(stores.watchedFoldersOf('active').raw, isNull);
        expect(device.released, isEmpty);
      },
    );

    test('switching the Account while a sync reads a file queues it for '
        'neither; the next sync of the first Account uploads it', () async {
      final uri = device.addFolder('Scans');
      final (c, stores) = await twoAccounts(uri);
      final folder = await add(c, uri, uploadExisting: false);
      final mine = stores.watchedFoldersOf('active');
      final syncedAt = mine.state.byId(folder.id)!.lastSyncedAt;
      device.write(uri, 'Letter.pdf', _letter);
      device.holdRead = Completer<void>();

      final syncing = sync(c).sync();
      await device.readHeld.future;
      await c
          .read(connectionControllerProvider.notifier)
          .switchAccount('other');
      expect(items(c), isEmpty);
      device.holdRead!.complete();
      final result = await syncing;
      await pumpEventQueue();

      expect(result.queued, 0);
      expect(result.complete, isFalse);
      expect(result.accountLeft, isTrue);
      expect(items(c), isEmpty);
      expect(instance.uploads, isEmpty);
      expect(mine.state.uploaded, isEmpty);
      expect(mine.state.byId(folder.id)!.lastSyncedAt, syncedAt);

      await c
          .read(connectionControllerProvider.notifier)
          .switchAccount('active');
      await c.read(capabilitiesProvider.future);
      expect((await sync(c).sync()).queued, 1);
      await settle(c, 1);

      expect(instance.uploads.single.fileName, 'Letter.pdf');
      expect(mine.state.uploaded, {_sha(_letter)});
    });

    for (final looked in [true, false]) {
      test(
        'switching to another Account and back while a sync reads a file '
        'still uploads it${looked ? '' : ', with the queue not shown'}',
        () async {
          final uri = device.addFolder('Scans');
          final (c, stores) = await twoAccounts(uri);
          await add(c, uri, uploadExisting: false);
          device.write(uri, 'Letter.pdf', _letter);
          device.holdRead = Completer<void>();
          final connection = c.read(connectionControllerProvider.notifier);

          final syncing = sync(c).sync();
          await device.readHeld.future;
          await connection.switchAccount('other');
          if (looked) expect(items(c), isEmpty);
          await connection.switchAccount('active');
          if (looked) expect(items(c), isEmpty);
          device.holdRead!.complete();
          final result = await syncing;
          await settle(c, 1);

          expect(result.queued, 1);
          expect(result.accountLeft, isFalse);
          expect(instance.uploads.single.fileName, 'Letter.pdf');
          expect(stores.watchedFoldersOf('active').state.uploaded, {
            _sha(_letter),
          });
        },
      );
    }

    test('signing in again as the same user while a sync reads a file still '
        'uploads it', () async {
      final uri = device.addFolder('Scans');
      final (c, _) = await twoAccounts(uri);
      await add(c, uri, uploadExisting: false);
      device.write(uri, 'Letter.pdf', _letter);
      device.holdRead = Completer<void>();
      const newKey = 'pai_eeee0000_n3wS3cretn3wS3cretn3wS3cr';
      instance.keys[newKey] = const FakeApiKey();

      final before = c.read(uploadRepositoryProvider);
      final syncing = sync(c).sync();
      await device.readHeld.future;
      await c
          .read(connectionControllerProvider.notifier)
          .connect(
            Credentials(
              url: InstanceUrl.parse(FakeInstance.baseUrl),
              apiKey: newKey,
            ),
          );
      expect(c.read(activeAccountIdProvider), 'active');
      expect(c.read(uploadRepositoryProvider), isNot(same(before)));
      device.holdRead!.complete();
      final result = await syncing;
      await settle(c, 1);

      expect(result.queued, 1);
      expect(instance.uploads.single.fileName, 'Letter.pdf');
    });

    test('signing out while a sync reads a file queues it for no other '
        'Account', () async {
      final uri = device.addFolder('Scans');
      final (c, stores) = await twoAccounts(uri);
      await add(c, uri, uploadExisting: false);
      device.write(uri, 'Letter.pdf', _letter);
      device.holdRead = Completer<void>();

      final syncing = sync(c).sync();
      await device.readHeld.future;
      await c.read(connectionControllerProvider.notifier).disconnect();
      expect(c.read(activeAccountIdProvider), 'other');
      expect(items(c), isEmpty);
      device.holdRead!.complete();
      final result = await syncing;
      await pumpEventQueue();

      expect(result.queued, 0);
      expect(items(c), isEmpty);
      expect(instance.uploads, isEmpty);
      expect(stores.watchedFoldersOf('active').state.folders, isEmpty);
    });

    test('signing out of the last Account while a sync reads a file leaves '
        'nothing for the Account signed in next', () async {
      final instance = FakeInstance();
      final c = await connect(instance: instance);
      final uri = device.addFolder('Scans');
      await add(c, uri, uploadExisting: false);
      device.write(uri, 'Letter.pdf', _letter);
      device.holdRead = Completer<void>();

      final syncing = sync(c).sync();
      await device.readHeld.future;
      final connection = c.read(connectionControllerProvider.notifier);
      await connection.disconnect();
      device.holdRead!.complete();
      expect((await syncing).queued, 0);
      expect(items(c), isEmpty);

      instance.keys[otherKey] = const FakeApiKey();
      await connection.connect(other.credentials);
      await c.read(capabilitiesProvider.future);
      await c.read(uploadControllerProvider.notifier).queuedWatchedHashes();
      await pumpEventQueue();

      expect(items(c), isEmpty);
      expect(instance.uploads, isEmpty);
    });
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
      'and path cache, gives up the folder access and, with no Watched '
      'Folder left, cancels the background job', () async {
    final c = await connect();
    final uri = device.addFolder('Scans', {'Letter.pdf': _letter});
    await add(c, uri, uploadExisting: false);
    await scheduler.schedule(unmeteredOnly: true);
    expect(store.state.uploaded, isNotEmpty);

    await c.read(connectionControllerProvider.notifier).disconnect();

    expect(store.raw, isNull);
    expect(device.released, [uri]);
    expect(scheduler.scheduled, isFalse);
  });

  group('a file without a staged copy', () {
    late FakeUploadStagingStore staging;

    Future<ProviderContainer> start(FakeInstance instance) async {
      final container = testContainer(
        httpAdapter: instance,
        store: FakeCredentialStore(fakeInstanceCredentials),
        folders: device,
        watchedFolders: store,
        preferences: preferences,
        scheduler: scheduler,
        uploadStaging: staging,
      );
      await container.read(connectionControllerProvider.future);
      await container.read(capabilitiesProvider.future);
      return container;
    }

    /// Watches a folder with one file, which the queue holds as [kind].
    Future<void> stuck(
      PersistedUploadKind kind, {
      String? stagedPath,
      UploadLibrary? library,
    }) async {
      final uri = device.addFolder('Scans', {'Letter.pdf': _letter});
      device.granted.add(uri);
      await store.update(
        (s) => s.copyWith(
          folders: [WatchedFolder(id: 'scans', uri: uri, name: 'Scans')],
        ),
      );
      await UploadQueueStore(preferences).write([
        PersistedUploadItem(
          id: 'stuck',
          fileName: 'Letter.pdf',
          kind: kind,
          createdAtMs: 1000,
          stagedPath: stagedPath,
          idempotencyKey: stagedPath == null ? null : 'key',
          library: library,
          origin: UploadOrigin(
            folderId: 'scans',
            folderName: 'Scans',
            sha256: _sha(_letter),
          ),
        ),
      ]);
    }

    setUp(() => staging = FakeUploadStagingStore());

    test('that could not be staged is uploaded by the next sync once it can '
        'be, without piling up', () async {
      final instance = FakeInstance();
      final c = await start(instance);
      staging.failNextStage = StateError('No space left on device');
      final folder = await add(
        c,
        device.addFolder('Scans', {'Letter.pdf': _letter}),
      );
      await settle(c, 1);
      final id = items(c).single.id;
      expect(items(c).single.canRetry, isFalse);

      staging.failNextStage = StateError('No space left on device');
      await sync(c).sync(folderId: folder.id);
      expect(items(c).single.id, id);
      expect(items(c).single.stage, UploadStage.failed);
      expect(store.state.uploaded, isEmpty);
      expect(instance.uploads, isEmpty);

      await sync(c).sync(folderId: folder.id);
      await _eventually(() => items(c).single.reachedInstance);

      expect(items(c).single.id, id);
      expect(instance.uploads.single.fileName, 'Letter.pdf');
      await _eventually(() => store.state.uploaded.isNotEmpty);
      expect(store.state.uploaded, {_sha(_letter)});
      expect((await sync(c).sync()).queued, 0);
    });

    test('the Instance holds by now leaves the queue', () async {
      await stuck(PersistedUploadKind.failed);
      final instance = FakeInstance(version: '4.9.1');
      instance.filesHeld[_sha(_letter)] = 7;
      final c = await start(instance);

      expect((await sync(c).sync()).queued, 0);

      expect(items(c), isEmpty);
      expect(await UploadQueueStore(preferences).read(), isEmpty);
      expect(store.state.uploaded, {_sha(_letter)});
      expect(instance.uploads, isEmpty);
    });

    test('keeps the Library and idempotency key it was queued with', () async {
      await stuck(
        PersistedUploadKind.sending,
        stagedPath: 'staged/gone',
        library: const UploadLibrary(id: 1, name: 'Old'),
      );
      await store.update(
        (s) => s.updateFolder(
          'scans',
          (f) => f.copyWith(library: const UploadLibrary(id: 2, name: 'New')),
        ),
      );
      final instance = FakeInstance();
      final c = await start(instance);

      await sync(c).sync();
      await _eventually(() => items(c).single.reachedInstance);

      expect(items(c).single.library?.id, 1);
      expect(instance.uploads.single.idempotencyKey, 'key');
    });

    test('removed by the user while the sync still reads is not '
        'uploaded', () async {
      await stuck(PersistedUploadKind.failed);
      final instance = FakeInstance();
      final c = await start(instance);
      await c.read(uploadControllerProvider.notifier).queuedWatchedHashes();
      final hold = device.holdRead = Completer<void>();
      final syncing = sync(c).sync();
      await device.readHeld.future;
      await c.read(uploadControllerProvider.notifier).remove('stuck');
      hold.complete();

      expect((await syncing).queued, 0);
      expect(items(c), isEmpty);
      expect(instance.uploads, isEmpty);
    });

    test('sent again by the user while others are staged is not sent '
        'twice', () async {
      await stuck(PersistedUploadKind.failed, stagedPath: 'staged/stuck');
      staging.files['staged/stuck'] = Uint8List.fromList(utf8.encode(_letter));
      final instance = FakeInstance();
      final c = await start(instance);
      final controller = c.read(uploadControllerProvider.notifier);
      await controller.queuedWatchedHashes();
      expect(items(c).single.canRetry, isTrue);
      // The copy vanishes while the app runs.
      staging.files.clear();
      device.write('content://tree/Scans', 'Receipt.pdf', _receipt);

      final hold = Completer<void>();
      staging.onStaged = (path) {
        // The first file is staged again; the next one takes a while.
        staging.onStaged = null;
        staging.holdStaging = hold;
      };
      final syncing = sync(c).sync();
      await _eventually(() => staging.files.containsKey('staged/stuck'));
      await pumpEventQueue();
      await controller.retry('stuck');
      await _eventually(() => items(c).single.reachedInstance);
      hold.complete();
      await syncing;
      await _eventually(() => instance.uploads.length > 1);
      await settle(c, 2);

      expect(instance.uploads.map((u) => u.fileName), [
        'Letter.pdf',
        'Receipt.pdf',
      ]);
      expect(items(c).every((i) => i.reachedInstance), isTrue);
    });

    test('is excluded once the user removes its row', () async {
      final instance = FakeInstance();
      final c = await start(instance);
      staging.failNextStage = StateError('No space left on device');
      await add(c, device.addFolder('Scans', {'Letter.pdf': _letter}));
      await settle(c, 1);

      await c
          .read(uploadControllerProvider.notifier)
          .remove(items(c).single.id);

      expect(store.state.uploaded, {_sha(_letter)});
      expect((await sync(c).sync()).queued, 0);
      expect(items(c), isEmpty);
    });

    test(
      'removed by the user while it is staged again stays removed',
      () async {
        await stuck(PersistedUploadKind.failed);
        final instance = FakeInstance();
        final c = await start(instance);
        final hold = staging.holdStaging = Completer<void>();
        await c.read(uploadControllerProvider.notifier).queuedWatchedHashes();
        final syncing = sync(c).sync();
        await pumpEventQueue();
        await c.read(uploadControllerProvider.notifier).remove('stuck');
        hold.complete();
        await syncing;
        await pumpEventQueue();

        expect(items(c), isEmpty);
        expect(staging.files, isEmpty);
        expect(instance.uploads, isEmpty);
      },
    );

    for (final (kind, path) in [
      (PersistedUploadKind.failed, null),
      (PersistedUploadKind.failed, 'staged/gone'),
      (PersistedUploadKind.waiting, 'staged/gone'),
      (PersistedUploadKind.sending, 'staged/gone'),
    ]) {
      test('kept as ${kind.name} (${path ?? 'never staged'}) is uploaded by '
          'the next sync after a restart', () async {
        await stuck(kind, stagedPath: path);
        final instance = FakeInstance();
        final c = await start(instance);

        expect((await sync(c).sync()).queued, 1);
        await _eventually(() => items(c).single.reachedInstance);

        expect(items(c).single.id, 'stuck');
        expect(instance.uploads.single.fileName, 'Letter.pdf');
      });
    }
  });

  group('in the background run', () {
    test('past its deadline reads no further file; the next sync goes on '
        'from there', () async {
      final c = await connect();
      final uri = device.addFolder('Scans', {'Letter.pdf': _letter});
      final folder = await add(c, uri, uploadExisting: false);
      final syncedAt = store.state.byId(folder.id)!.lastSyncedAt;
      device.write(uri, 'Invoice.pdf', _invoice);

      final stopped = await sync(c).sync(deadline: c.read(nowProvider)());

      expect(stopped.complete, isFalse);
      expect(stopped.queued, 0);
      expect(device.reads['$uri/document/Invoice.pdf'], isNull);
      expect(store.state.byId(folder.id)!.lastSyncedAt, syncedAt);
      // What it knew of the files it did not read stays.
      expect(store.state.pathCache[folder.id]!.keys, ['Letter.pdf']);

      final next = await sync(c).sync();

      expect(next.complete, isTrue);
      expect(next.queued, 1);
      await settle(c, 1);
      expect(items(c).single.fileName, 'Invoice.pdf');
    });

    test('on a metered network leaves out the folders that wait for an '
        'unmetered one', () async {
      final c = await connect();
      final wifi = await add(
        c,
        device.addFolder('Scans', {'Letter.pdf': _letter}),
        uploadExisting: false,
      );
      final mobile = await add(
        c,
        device.addFolder('Phone', {'Invoice.pdf': _invoice}),
        uploadExisting: false,
      );
      await sync(c).setAllowMetered(mobile.id, allow: true);
      device.write('content://tree/Scans', 'Receipt.pdf', _receipt);
      device.write('content://tree/Phone', 'Receipt2.pdf', '%PDF-1.4 R2');

      final result = await sync(c).sync(metered: true);

      expect(result.waitingForUnmetered, {wifi.id});
      expect(result.queued, 1);
      await settle(c, 1);
      expect(items(c).single.fileName, 'Receipt2.pdf');
      expect(store.state.byId(mobile.id)!.allowMetered, isTrue);
    });
  });
}
