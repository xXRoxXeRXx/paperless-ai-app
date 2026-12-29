import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart' show FormData, HttpClientAdapter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/background/app_locks.dart';
import 'package:paperless_ai/core/clock/now.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/pinned_documents/pinned_documents_store.dart';
import 'package:paperless_ai/core/upload/upload_queue_store.dart';
import 'package:paperless_ai/features/documents_provider/data/archive_browser.dart';
import 'package:paperless_ai/features/documents_provider/data/archive_change_signal.dart';
import 'package:paperless_ai/features/documents_provider/data/archive_entry_id.dart';
import 'package:paperless_ai/features/documents_provider/data/change_kept_notice.dart';
import 'package:paperless_ai/l10n/generated/app_localizations_en.dart';

import '../../support/fake_account_stores.dart';
import '../../support/fake_archive_change_signal.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_local_notifications.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/fake_preference_store.dart';
import '../../support/test_container.dart';

const _root = ArchiveEntryId(ArchiveEntryKind.root);
const _all = ArchiveEntryId(ArchiveEntryKind.allDocuments);
const _item = '0123456789abcdef01234567';

final _png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2, 3]);
final _pdf = Uint8List.fromList(utf8.encode('%PDF-1.4 offline'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final anna = Account(
    id: 'anna',
    credentials: fakeInstanceCredentials,
    username: 'anna',
  );

  late Directory temp;
  late FakeAccountStores stores;
  late FakeCredentialStore credentials;
  late FakeLocalNotifications notifications;
  late FakeArchiveChangeSignal changes;
  late ProviderContainer container;
  late FakePreferenceStore preferences;

  /// Runs whenever the browser waits.
  void Function()? onWait;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('archive_browser');
    addTearDown(() => temp.deleteSync(recursive: true));
    stores = FakeAccountStores();
    notifications = FakeLocalNotifications();
    preferences = FakePreferenceStore();
    onWait = null;
    changes = FakeArchiveChangeSignal();
    credentials = FakeCredentialStore()
      ..accounts = AccountList(accounts: [anna], activeId: 'anna');
  });

  ArchiveBrowser browse(HttpClientAdapter instance, {AppLocks? locks}) {
    container = testContainer(
      httpAdapter: instance,
      store: credentials,
      accountStores: stores,
      notifications: notifications,
      preferences: preferences,
      locks: locks,
      overrides: [
        archiveChangeSignalProvider.overrideWithValue(changes),
        waitProvider.overrideWithValue((_) async => onWait?.call()),
      ],
    );
    final browser = ArchiveBrowser(container, l10n: AppLocalizationsEn());
    addTearDown(browser.close);
    return browser;
  }

  String save(List<int> bytes) {
    final file = File('${temp.path}/saved')..writeAsBytesSync(bytes);
    return file.path;
  }

  Future<List<PersistedUploadItem>> queue() =>
      container.read(uploadQueueStoreForAccountProvider('anna')).read();

  Future<void> pin(int id, String title, Uint8List bytes) => stores
      .pinnedDocumentsOf('anna')
      .save(
        PinnedDocument(
          documentId: id,
          title: title,
          pinnedAt: DateTime.utc(2026),
        ),
        fileBytes: bytes,
      );

  group('Paperless-AI', () {
    late FakeInstance instance;
    late ArchiveBrowser browser;

    setUp(() {
      instance = FakeInstance()
        ..documents = [
          const FakeDocument(1, title: 'Rent 1/2'),
          const FakeDocument(2, title: 'Photo', mimeType: 'image/png'),
        ];
      browser = browse(instance);
    });

    test(
      'the top holds a folder for each thing the Account may read',
      () async {
        final page = await browser.list('anna', _root);
        final names = [for (final e in page.entries) e.name];
        expect(names.first, 'All documents');
        expect(
          names,
          containsAll(['Correspondents', 'Document types', 'Tags']),
        );
        expect(page.entries.first.canCreate, isTrue);
        expect(page.entries.last.canCreate, isFalse);
      },
    );

    test(
      'a Document is a file named after its title, with its rights',
      () async {
        final entries = (await browser.list('anna', _all)).entries;
        final rent = entries.firstWhere((e) => e.id.id == 1);
        expect(rent.name, 'Rent 1 2.pdf');
        expect(rent.mimeType, 'application/pdf');
        expect(rent.canWrite && rent.canRename && rent.canDelete, isTrue);
        expect(entries.firstWhere((e) => e.id.id == 2).name, 'Photo.png');
      },
    );

    test('a key that only reads offers no changes', () async {
      final readOnly = FakeInstance(
        keys: {
          FakeInstance.validKey: const FakeApiKey(scopes: {'read'}),
        },
      )..documents = [const FakeDocument(1)];
      final entry = (await browse(readOnly).list('anna', _all)).entries.single;
      expect(entry.canWrite || entry.canRename || entry.canDelete, isFalse);
    });

    test('folders are newest first by document date, "Recent" by when it '
        'was added', () async {
      instance.documents = const [
        FakeDocument(
          1,
          title: 'A',
          created: '2026-01-05',
          added: '2026-10-03T08:00:00.000Z',
        ),
        FakeDocument(
          2,
          title: 'B',
          created: '2026-03-05',
          added: '2026-10-01T08:00:00.000Z',
        ),
        FakeDocument(
          3,
          title: 'C',
          created: '2026-02-05',
          added: '2026-10-02T08:00:00.000Z',
        ),
      ];
      final listed = (await browser.list('anna', _all)).entries;
      expect(listed.map((e) => e.id.id), [2, 3, 1]);
      expect(listed.map((e) => e.modified!.month), [3, 2, 1]);
      final recent = (await browser.recent('anna')).entries;
      expect(recent.map((e) => e.id.id), [1, 3, 2]);
      expect(recent.map((e) => e.modified!.month), everyElement(10));
    });

    test('lists page by page until every Document is there', () async {
      instance.documents = [for (var i = 1; i <= 130; i++) FakeDocument(i)];
      final ids = <int?>{};
      String? cursor;
      do {
        final page = await browser.list('anna', _all, cursor: cursor);
        ids.addAll(page.entries.map((e) => e.id.id));
        cursor = page.nextCursor;
      } while (cursor != null);
      expect(ids, hasLength(130));
    });

    test('a tag folder holds the Documents with that tag', () async {
      instance.documents = [
        const FakeDocument(1, tags: [5]),
        const FakeDocument(2, tags: [7]),
      ];
      final tags = await browser.list(
        'anna',
        const ArchiveEntryId(ArchiveEntryKind.tags),
      );
      final folder = tags.entries.firstWhere((e) => e.id.id == 5);
      final page = await browser.list('anna', folder.id);
      expect([for (final e in page.entries) e.id.id], [1]);
    });

    test(
      'out of reach, the pinned Documents show, searched by title',
      () async {
        await pin(1, 'Rent', _pdf);
        await pin(2, 'Photo', _png);
        instance.networkFailure = FakeNetworkFailure.unreachable;

        final all = await browser.list('anna', _all);
        expect(all.notice, ArchiveNotice.offline);
        expect([
          for (final e in all.entries) e.name,
        ], unorderedEquals(['Rent.pdf', 'Photo.png']));
        expect(all.entries.every((e) => !e.canWrite), isTrue);
        final found = await browser.search('anna', 'ren');
        expect([for (final e in found.entries) e.name], ['Rent.pdf']);
        final opened = await browser.open(
          'anna',
          1,
          mimeType: 'application/pdf',
        );
        expect(opened.file.bytes, _pdf);
        expect(
          () => browser.list(
            'anna',
            const ArchiveEntryId(ArchiveEntryKind.tag, id: 5),
          ),
          throwsA(isA<UnreachableError>()),
        );
      },
    );

    test(
      'a file that is no PDF is the original, never its archived PDF',
      () async {
        instance
          ..documents = [
            const FakeDocument(2, mimeType: 'image/png', hasArchive: true),
          ]
          ..files[2] = _pdf
          ..originals[2] = _png;
        // The app has the archived PDF cached.
        stores.cacheOf('anna').write('file/2', _pdf);

        final opened = await browser.open('anna', 2, mimeType: 'image/png');
        expect(opened.file.bytes, _png);
        expect(opened.file.mimeType, 'image/png');
      },
    );

    test('renaming changes the title, without the extension', () async {
      await browser.rename('anna', 1, 'Rent May.pdf');
      expect(instance.documents.first.title, 'Rent May');
      expect(changes.sent.single.kind, ArchiveChangeKind.details);
    });

    test('deleting trashes the Document and forgets its pin', () async {
      await pin(1, 'Rent', _pdf);
      await browser.delete('anna', 1);
      expect([for (final d in instance.documents) d.id], [2]);
      expect(await stores.pinnedDocumentsOf('anna').readAll(), isEmpty);
      expect(changes.sent.single.kind, ArchiveChangeKind.deleted);
    });

    test('a changed file becomes a new version, also offline', () async {
      await pin(1, 'Rent', _pdf);
      final opened = await browser.open(
        'anna',
        1,
        mimeType: 'application/pdf',
        forWriting: true,
      );
      final changed = Uint8List.fromList(utf8.encode('%PDF-1.4 changed'));
      instance.files[1] = changed;

      final saved = await browser.saveVersion(
        'anna',
        1,
        path: save(changed),
        name: 'Rent.pdf',
        mimeType: 'application/pdf',
        revision: opened.revision,
      );
      expect(saved, SavedVersion.stored);
      expect(instance.versionUploads.single.document, 1);
      expect(instance.versionUploads.single.length, changed.length);
      expect(stores.pinnedDocumentsOf('anna').files[1], changed);
      expect(await queue(), isEmpty);
      expect(changes.sent.single.kind, ArchiveChangeKind.file);
    });

    for (final (reason, prepare) in <(String, void Function())>[
      ('changed on the Instance', () => instance.currentVersions[1] = 9),
      ('refused', () => instance.rejectVersions = true),
      (
        'out of reach',
        () => instance.networkFailure = FakeNetworkFailure.unreachable,
      ),
    ]) {
      test(
        'a changed file is kept as a new upload when it is $reason',
        () async {
          final opened = await browser.open(
            'anna',
            1,
            mimeType: 'application/pdf',
            forWriting: true,
          );
          prepare();
          final saved = await browser.saveVersion(
            'anna',
            1,
            path: save(_pdf),
            name: 'Rent.pdf',
            mimeType: 'application/pdf',
            revision: opened.revision,
          );
          expect(saved, SavedVersion.queued);
          expect(instance.versionUploads, isEmpty);
          final item = (await queue()).single;
          expect(item.fileName, 'Rent.pdf');
          expect(item.kind, PersistedUploadKind.waiting);
          expect(notifications.providerAlerts, hasLength(1));
        },
      );
    }

    Future<SavedVersion> change({int? libraryId}) => browser.saveVersion(
      'anna',
      1,
      path: save(_pdf),
      name: 'Rent.pdf',
      mimeType: 'application/pdf',
      revision: null,
      libraryId: libraryId,
    );

    test("a kept change stays in its Document's Library", () async {
      instance
        ..rejectVersions = true
        ..libraries = const [
          FakeLibrary(id: 1, name: 'Family', role: 'owner'),
          FakeLibrary(id: 4, name: 'Private', role: 'owner'),
        ];
      expect(await change(libraryId: 4), SavedVersion.queued);
      expect((await queue()).single.library?.id, 4);
    });

    test('a version whose answer was lost is not kept a second time', () async {
      instance.loseAnswer = (request) => request.uri.path.endsWith('/versions')
          ? FakeLostAnswer.timeout
          : null;
      expect(await change(), SavedVersion.stored);
      expect(await queue(), isEmpty);
      expect(notifications.providerAlerts, isEmpty);
    });

    test('without notifications, a kept change is told in the app', () async {
      notifications.allowed = false;
      instance.rejectVersions = true;
      await change();
      expect(await ChangeKeptNotice(preferences).take(), isTrue);
    });

    test('a new offline file stays although its thumbnail fails', () async {
      await pin(1, 'Rent', _png);
      instance.failRequest = (request) =>
          request.uri.path.endsWith('/thumb') ? 500 : null;
      await change();
      expect(
        stores.pinnedDocumentsOf('anna').files[1],
        FakeInstance.fileBytes(instance.documents.first),
      );
    });

    test('a Document unpinned meanwhile is not pinned again', () async {
      await pin(1, 'Rent', _pdf);
      instance.holdRequest = (request) => request.uri.path.endsWith('/file')
          ? stores.pinnedDocumentsOf('anna').remove(1)
          : null;
      await change();
      expect(await stores.pinnedDocumentsOf('anna').readAll(), isEmpty);
    });

    test('a saved file is sent once the app lets go of the queue', () async {
      final locks = InProcessAppLocks();
      browser = browse(instance, locks: locks);
      await browser.queueUpload(
        'anna',
        _item,
        path: save(_pdf),
        name: 'Letter.pdf',
        mimeType: 'application/pdf',
      );
      final lease = await locks.tryHold(uploadSendLock('anna'));
      onWait = () => lease!.release();
      await browser.sendUploads('anna');
      expect(instance.uploads, hasLength(1));
    });

    test('a Watched Folder file that keeps failing is still told', () async {
      await browser.queueUpload(
        'anna',
        _item,
        path: save(_pdf),
        name: 'Letter.pdf',
        mimeType: 'application/pdf',
      );
      final store = container.read(uploadQueueStoreForAccountProvider('anna'));
      final item = (await store.read()).single;
      await store.merge(
        changed: [
          PersistedUploadItem(
            id: item.id,
            fileName: item.fileName,
            kind: item.kind,
            createdAtMs: item.createdAtMs,
            stagedPath: item.stagedPath,
            mimeType: item.mimeType,
            fileLength: item.fileLength,
            idempotencyKey: item.idempotencyKey,
            origin: const UploadOrigin(
              folderId: 'f',
              folderName: 'Scans',
              sha256: 'abc',
            ),
            failedRuns: 2,
          ),
        ],
      );
      instance.failRequest = (request) =>
          request.uri.path.endsWith('/upload') && request.data is FormData
          ? 500
          : null;
      await browser.sendUploads('anna');
      expect(notifications.watchedFolderAlerts, hasLength(1));
    });

    test('a saved file is uploaded and found again under its id', () async {
      await browser.queueUpload(
        'anna',
        _item,
        path: save(_pdf),
        name: 'Letter.pdf',
        mimeType: 'application/pdf',
      );
      expect((await browser.savedFile('anna', _item)).staged, isNotNull);

      await browser.sendUploads('anna');
      expect(instance.uploads.single.fileName, 'Letter.pdf');
      final stored = await browser.savedFile('anna', _item);
      expect(stored.documentId, instance.documents.last.id);
    });

    test('a saved file waits in the queue while out of reach', () async {
      instance.networkFailure = FakeNetworkFailure.unreachable;
      await browser.queueUpload(
        'anna',
        _item,
        path: save(_pdf),
        name: 'Letter.pdf',
        mimeType: 'application/pdf',
      );
      await browser.sendUploads('anna');
      expect((await queue()).single.kind, PersistedUploadKind.waiting);

      instance.networkFailure = null;
      await browser.sendUploads('anna');
      expect(instance.uploads, hasLength(1));
    });

    test('a file saved into a Library goes to that Library', () async {
      instance.libraries = const [
        FakeLibrary(id: 1, name: 'Home', role: 'owner'),
        FakeLibrary(id: 4, name: 'Work', role: 'editor'),
        FakeLibrary(id: 5, name: 'Club', role: 'viewer'),
      ];
      final folders = (await browser.list(
        'anna',
        const ArchiveEntryId(ArchiveEntryKind.libraries),
      )).entries;
      expect(
        {for (final f in folders) f.name: f.canCreate},
        {'Home': true, 'Work': true, 'Club': false},
      );
      await browser.queueUpload(
        'anna',
        _item,
        path: save(_pdf),
        name: 'Letter.pdf',
        mimeType: 'application/pdf',
        libraryId: 4,
      );
      await browser.sendUploads('anna');
      expect(instance.uploads.single.fields['libraryId'], ['4']);
    });

    test('after sign-out nothing is there and nothing is kept', () async {
      await browser.list('anna', _all);
      credentials.accounts = AccountList.empty;
      final gone = throwsA(isA<ArchiveEntryNotFound>());
      await expectLater(browser.list('anna', _all), gone);
      await expectLater(browser.open('anna', 1, mimeType: null), gone);
      await expectLater(
        browser.queueUpload(
          'anna',
          _item,
          path: save(_pdf),
          name: 'Letter.pdf',
          mimeType: 'application/pdf',
        ),
        gone,
      );
      expect(await queue(), isEmpty);
    });

    test('signing out while a file loads leaves no copy of it', () async {
      instance.holdRequest = (request) {
        if (!request.uri.path.endsWith('/file')) return null;
        credentials.accounts = AccountList.empty;
        return Future.value();
      };
      await expectLater(
        browser.open('anna', 1, mimeType: 'application/pdf'),
        throwsA(isA<ArchiveEntryNotFound>()),
      );
      expect(await stores.cacheOf('anna').read('file/1'), isNull);
    });
  });

  group('Paperless-ngx', () {
    late FakeNgxInstance instance;

    void signIn(String version) {
      instance = FakeNgxInstance(
        version: version,
        apiVersions: version.startsWith('3') ? {9, 10} : null,
      )..documents = [FakeNgxDocument(id: 1, title: 'Rent')];
      credentials.accounts = AccountList(
        accounts: [
          Account(
            id: 'anna',
            credentials: Credentials(
              url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
              apiKey: FakeNgxInstance.defaultUser.token,
              instanceType: InstanceType.paperlessNgx,
            ),
          ),
        ],
        activeId: 'anna',
      );
    }

    test('a Document the user may not change offers no changes', () async {
      signIn('3.0.0');
      instance.documents = [
        FakeNgxDocument(id: 1, title: 'Rent'),
        FakeNgxDocument(id: 2, title: 'Shared', userCanChange: false),
      ];
      final entries = (await browse(instance).list('anna', _all)).entries;
      ArchiveEntry entry(int id) => entries.firstWhere((e) => e.id.id == id);

      expect(entry(1).canDelete, isTrue);
      final shared = entry(2);
      expect(shared.canDelete, isFalse);
      expect(shared.canWrite || shared.canRename, isFalse);
    });

    test('3.x stores a changed file as a new version', () async {
      signIn('3.0.0');
      final browser = browse(instance);
      final entry = (await browser.list('anna', _all)).entries.single;
      expect(entry.canWrite, isTrue);
      final opened = await browser.open(
        'anna',
        1,
        mimeType: 'application/pdf',
        forWriting: true,
      );
      Future<SavedVersion> change() => browser.saveVersion(
        'anna',
        1,
        path: save(_pdf),
        name: 'Rent.pdf',
        mimeType: 'application/pdf',
        revision: opened.revision,
      );
      expect(await change(), SavedVersion.stored);
      expect(instance.versionUploads.single.bytes, _pdf);

      instance.versionTaskStatus = 'FAILURE';
      expect(await change(), SavedVersion.queued);
    });

    Future<SavedVersion> store() => browse(instance).saveVersion(
      'anna',
      1,
      path: save(_pdf),
      name: 'Rent.pdf',
      mimeType: 'application/pdf',
      revision: null,
    );

    test(
      'a change refused as a duplicate of another Document is kept',
      () async {
        signIn('3.0.0');
        instance
          ..versionTaskStatus = 'FAILURE'
          ..versionDuplicateOf = 9;
        expect(await store(), SavedVersion.queued);
        instance.versionDuplicateOf = 1;
        expect(await store(), SavedVersion.stored);
      },
    );

    test('a failed check does not hide that the change is refused', () async {
      signIn('3.0.0');
      instance.versionTaskStatus = 'FAILURE';
      var checks = 0;
      instance.failRequest = (request) =>
          request.uri.path == '/api/tasks/' && checks++ == 0 ? 503 : null;
      expect(await store(), SavedVersion.queued);
      expect(checks, 2);
    });

    test('a task that can never be checked leaves the change kept', () async {
      signIn('3.0.0');
      instance.failRequest = (request) =>
          request.uri.path == '/api/tasks/' ? 503 : null;
      expect(await store(), SavedVersion.queued);
    });

    test('2.x keeps no versions, so its files can only be read', () async {
      signIn('2.20.0');
      final entry = (await browse(instance).list('anna', _all)).entries.single;
      expect(entry.canWrite, isFalse);
      expect(entry.canRename, isTrue);
    });
  });
}
