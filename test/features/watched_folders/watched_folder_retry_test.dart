import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/upload/upload_file.dart';
import 'package:paperless_ai/core/upload/upload_library_store.dart';
import 'package:paperless_ai/core/upload/upload_queue_store.dart';
import 'package:paperless_ai/core/upload/watched_folder_store.dart';
import 'package:paperless_ai/features/watched_folders/background/watched_folder_run.dart';
import 'package:paperless_ai/l10n/generated/app_localizations_en.dart';

import '../../support/fake_account_stores.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_folder_access.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_local_notifications.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/fake_preference_store.dart';
import '../../support/test_container.dart';

String _sha(String content) => sha256.convert(utf8.encode(content)).toString();

/// A file from a Watched Folder that failed is sent again by the next
/// background run; after 3 failed runs in a row the user is told once. A
/// file the Instance rejected or already holds is never sent again.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final anna = Account(id: 'anna', credentials: fakeInstanceCredentials);

  late FakeFolderAccess device;
  late FakeAccountStores stores;
  late FakeInstance instance;
  late FakeLocalNotifications notifications;
  late FakePreferenceStore preferences;
  late ProviderContainer container;

  setUp(() {
    device = FakeFolderAccess();
    stores = FakeAccountStores();
    instance = FakeInstance();
    notifications = FakeLocalNotifications();
    preferences = FakePreferenceStore();
    container = testContainer(
      instance: instance,
      store: FakeCredentialStore()
        ..accounts = AccountList(accounts: [anna], activeId: anna.id),
      folders: device,
      accountStores: stores,
      notifications: notifications,
      preferences: preferences,
    );
  });

  Future<void> watch(Map<String, String> files) async {
    final uri = device.addFolder('Scans', files);
    device.granted.add(uri);
    await stores
        .watchedFoldersOf(anna.id)
        .update(
          (s) => s.copyWith(
            folders: [WatchedFolder(id: 'scans', uri: uri, name: 'Scans')],
          ),
        );
  }

  UploadQueueStore queue() =>
      container.read(uploadQueueStoreForAccountProvider(anna.id));

  Set<String> uploadRecord() => stores.watchedFoldersOf(anna.id).state.uploaded;

  Future<WatchedFolderRunResult> run() =>
      WatchedFolderRun(container, l10n: AppLocalizationsEn()).run();

  final failures = {
    'the network drops': const FakeUploadFailure.network(),
    'the Instance answers 502': const FakeUploadFailure.status(502),
  };
  for (final MapEntry(key: name, value: failure) in failures.entries) {
    test('when $name, the file is sent again by the next run with the same '
        'idempotency key', () async {
      await watch({'Letter.pdf': '%PDF letter'});
      instance.failUploads = failure;

      expect((await run()).failed, 1);
      final failed = (await queue().read()).single;
      expect(failed.kind, PersistedUploadKind.failed);
      expect(failed.failedRuns, 1);

      instance.failUploads = null;
      final result = await run();

      expect(result.sent, 1);
      expect(instance.uploads.single.fileName, 'Letter.pdf');
      expect(instance.uploads.single.idempotencyKey, failed.idempotencyKey);
      expect(uploadRecord(), {_sha('%PDF letter')});
      expect(stores.uploadStagingOf(anna.id).files, isEmpty);
      expect(notifications.watchedFolderAlerts, isEmpty);
    });
  }

  test('while the Instance cannot be reached at all, each run counts as '
      'failed: after 3 the user is told once, and the file is sent once it '
      'is back', () async {
    await watch({'Letter.pdf': '%PDF letter'});
    instance.serverErrorStatus = 502;

    await run();
    await run();
    expect(notifications.watchedFolderAlerts, isEmpty);
    await run();

    expect(notifications.watchedFolderAlerts, hasLength(1));
    expect(notifications.watchedFolderAlerts.single.body, contains('Letter'));
    final waiting = (await queue().read()).single;
    expect(waiting.kind, PersistedUploadKind.waiting);
    expect(waiting.failedRuns, 3);

    instance.serverErrorStatus = null;
    expect((await run()).sent, 1);
    expect((await queue().read()).single.failedRuns, 0);
  });

  test('when the answer to an upload was lost, the retry stores no second '
      'Document', () async {
    await watch({'Letter.pdf': '%PDF letter'});
    final before = instance.documents.length;
    instance.loseNextUploadAnswer = true;

    expect((await run()).failed, 1);
    expect((await run()).sent, 1);

    expect(instance.documents.length, before + 1);
    expect(uploadRecord(), {_sha('%PDF letter')});
    expect(
      (await queue().read()).single.kind,
      isNot(PersistedUploadKind.duplicate),
    );
  });

  test('a file that could not be staged is sent by the next run', () async {
    await watch({'Letter.pdf': '%PDF letter'});
    stores.uploadStagingOf(anna.id).failNextStage = StateError('No space');

    await run();
    expect(instance.uploads, isEmpty);
    expect(uploadRecord(), isEmpty);

    expect((await run()).sent, 1);
    expect(uploadRecord(), {_sha('%PDF letter')});
  });

  // One left sending may still be sent by the app: the first run only finds
  // out that its copy is gone.
  for (final (kind, path, runs) in [
    (PersistedUploadKind.failed, null, 1),
    (PersistedUploadKind.failed, 'staged/gone', 1),
    (PersistedUploadKind.waiting, 'staged/gone', 1),
    (PersistedUploadKind.sending, 'staged/gone', 2),
  ]) {
    test('a file kept as ${kind.name} (${path ?? 'never staged'}) without a '
        'staged copy is staged again and sent, in the same row', () async {
      await watch({'Letter.pdf': '%PDF letter'});
      await queue().write([
        PersistedUploadItem(
          id: 'stuck',
          fileName: 'Letter.pdf',
          kind: kind,
          createdAtMs: 1000,
          stagedPath: path,
          idempotencyKey: path == null ? null : 'key',
          origin: UploadOrigin(
            folderId: 'scans',
            folderName: 'Scans',
            sha256: _sha('%PDF letter'),
          ),
        ),
      ]);

      for (var i = 1; i < runs; i++) {
        expect((await run()).sent, 0);
      }
      expect((await run()).sent, 1);

      expect((await queue().read()).single.id, 'stuck');
      expect(instance.uploads, hasLength(1));
      expect(uploadRecord(), {_sha('%PDF letter')});
      expect(stores.uploadStagingOf(anna.id).files, isEmpty);
    });
  }

  test('a file staged again keeps the Library and the idempotency key it was '
      'queued with', () async {
    await watch({'Letter.pdf': '%PDF letter'});
    await queue().write([
      PersistedUploadItem(
        id: 'stuck',
        fileName: 'Letter.pdf',
        kind: PersistedUploadKind.sending,
        createdAtMs: 1000,
        stagedPath: 'staged/gone',
        idempotencyKey: 'key',
        library: const UploadLibrary(id: 1, name: 'Old'),
        origin: UploadOrigin(
          folderId: 'scans',
          folderName: 'Scans',
          sha256: _sha('%PDF letter'),
        ),
      ),
    ]);
    await stores
        .watchedFoldersOf(anna.id)
        .update(
          (s) => s.updateFolder(
            'scans',
            (f) => f.copyWith(library: const UploadLibrary(id: 2, name: 'New')),
          ),
        );

    // The first run only finds out that the copy is gone.
    await run();
    expect((await queue().read()).single.idempotencyKey, 'key');
    await run();

    expect(instance.uploads.single.idempotencyKey, 'key');
    expect((await queue().read()).single.library?.id, 1);
  });

  test('a failed file without a staged copy leaves the queue once the upload '
      'record has it', () async {
    await watch({'Letter.pdf': '%PDF letter'});
    await stores
        .watchedFoldersOf(anna.id)
        .update((s) => s.copyWith(uploaded: {_sha('%PDF letter')}));
    await queue().write([
      PersistedUploadItem(
        id: 'stuck',
        fileName: 'Letter.pdf',
        kind: PersistedUploadKind.failed,
        createdAtMs: 1000,
        origin: UploadOrigin(
          folderId: 'scans',
          folderName: 'Scans',
          sha256: _sha('%PDF letter'),
        ),
      ),
    ]);

    await run();

    expect(await queue().read(), isEmpty);
    expect(instance.uploads, isEmpty);
  });

  test('a file the Instance could not store is sent again too', () async {
    await watch({'Letter.pdf': '%PDF letter'});
    instance.uploadOutcome = (_) => FakeUploadOutcome.failed;
    await run();

    instance.uploadOutcome = (_) => FakeUploadOutcome.stored;
    expect((await run()).sent, 1);
  });

  test('after 3 failed runs in a row the user is told once, naming the file '
      'and folder; the runs go on trying', () async {
    await watch({'Letter.pdf': '%PDF letter'});
    instance.failUploads = const FakeUploadFailure.network();

    await run();
    await run();
    expect(notifications.watchedFolderAlerts, isEmpty);

    await run();
    expect(notifications.watchedFolderAlerts, hasLength(1));
    final alert = notifications.watchedFolderAlerts.single;
    expect(alert.title, 'Uploads from Watched Folders keep failing');
    expect(alert.body, contains('Letter.pdf'));
    expect(alert.body, contains('Scans'));

    await run();
    expect(notifications.watchedFolderAlerts, hasLength(1));
    expect((await queue().read()).single.failedRuns, 4);

    instance.failUploads = null;
    expect((await run()).sent, 1);
    expect(instance.uploads.single.fileName, 'Letter.pdf');
  });

  test('a success after failed runs uploads the file, resets the count and '
      'tells nothing', () async {
    await watch({'Letter.pdf': '%PDF letter'});
    instance.failUploads = const FakeUploadFailure.status(503);
    await run();
    await run();

    instance.failUploads = null;
    await run();

    expect(instance.uploads, hasLength(1));
    expect(
      (await queue().read()).single.kind,
      isNot(PersistedUploadKind.failed),
    );
    expect((await queue().read()).single.failedRuns, 0);
    expect(notifications.watchedFolderAlerts, isEmpty);
  });

  test(
    'several files failing in the same run share one notification',
    () async {
      await watch({'Letter.pdf': '%PDF letter', 'Invoice.pdf': '%PDF invoice'});
      instance.failUploads = const FakeUploadFailure.network();

      for (var i = 0; i < 3; i++) {
        await run();
      }

      final alert = notifications.watchedFolderAlerts.single;
      expect(alert.body, contains('2 files'));
      expect(alert.body, isNot(contains('Letter.pdf')));
    },
  );

  test('with the app lock on, the notification names no file and no '
      'folder', () async {
    await preferences.setBool('app_lock_enabled', true);
    await watch({'Letter.pdf': '%PDF letter'});
    instance.failUploads = const FakeUploadFailure.network();

    for (var i = 0; i < 3; i++) {
      await run();
    }

    final alert = notifications.watchedFolderAlerts.single;
    for (final text in [alert.title, alert.body]) {
      expect(text, isNot(contains('Letter')));
      expect(text, isNot(contains('Scans')));
    }
  });

  test('a file the user chose that failed waits for "Try again": the run '
      'does not send it', () async {
    await watch({});
    final staged = await stores
        .uploadStagingOf(anna.id)
        .stage(
          'm1',
          UploadFile.fromBytes(
            Uint8List.fromList(utf8.encode('%PDF chosen')),
            name: 'Chosen.pdf',
          ),
        );
    await queue().write([
      PersistedUploadItem(
        id: 'm1',
        fileName: 'Chosen.pdf',
        kind: PersistedUploadKind.failed,
        createdAtMs: 0,
        stagedPath: staged.path,
        mimeType: staged.mimeType,
        fileLength: staged.length,
        idempotencyKey: 'key-m1',
      ),
    ]);

    await run();

    expect(instance.uploads, isEmpty);
    expect((await queue().read()).single.kind, PersistedUploadKind.failed);
  });

  test('a file the Instance rejected is never sent again, even once its row '
      'is gone', () async {
    await watch({'Letter.pdf': '%PDF letter'});
    instance.uploadOutcome = (_) => FakeUploadOutcome.rejected;

    expect((await run()).failed, 1);
    expect((await queue().read()).single.kind, PersistedUploadKind.rejected);
    expect(uploadRecord(), {_sha('%PDF letter')});

    instance.uploadOutcome = (_) => FakeUploadOutcome.stored;
    await run();
    await queue().write(const []);
    final result = await run();

    expect(result.queued, 0);
    expect(instance.uploads, hasLength(1));
  });

  test('a duplicate answer counts as done and is not sent again', () async {
    await watch({'Letter.pdf': '%PDF letter'});
    instance.uploadOutcome = (_) => FakeUploadOutcome.duplicate;

    expect((await run()).sent, 1);
    expect((await queue().read()).single.kind, PersistedUploadKind.duplicate);
    expect(uploadRecord(), {_sha('%PDF letter')});

    await queue().write(const []);
    await run();

    expect(instance.uploads, hasLength(1));
  });

  group('on Paperless-ngx', () {
    late FakeNgxInstance ngx;

    setUp(() {
      ngx = FakeNgxInstance();
      container = testContainer(
        httpAdapter: ngx,
        store: FakeCredentialStore()
          ..accounts = AccountList(
            accounts: [
              Account(
                id: anna.id,
                credentials: Credentials(
                  url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
                  apiKey: FakeNgxInstance.validToken,
                  instanceType: InstanceType.paperlessNgx,
                ),
              ),
            ],
            activeId: anna.id,
          ),
        folders: device,
        accountStores: stores,
        notifications: notifications,
        preferences: preferences,
      );
    });

    test('a file that failed with an error answer is sent again by the next '
        'run', () async {
      await watch({'Letter.pdf': '%PDF letter'});
      ngx.failUploads = const FakeUploadFailure.status(500);

      expect((await run()).failed, 1);
      expect(ngx.uploads, isEmpty);

      ngx.failUploads = null;
      expect((await run()).sent, 1);
      expect(ngx.uploads.single.fileName, 'Letter.pdf');
      expect(uploadRecord(), {_sha('%PDF letter')});
    });

    test('a file of a type it refuses is never sent again', () async {
      ngx.supportedUploadTypes.remove('application/pdf');
      await watch({'Letter.pdf': '%PDF letter'});

      await run();
      expect((await queue().read()).single.kind, PersistedUploadKind.rejected);

      ngx.supportedUploadTypes.add('application/pdf');
      await queue().write(const []);
      await run();

      expect(ngx.uploads, isEmpty);
      expect(uploadRecord(), {_sha('%PDF letter')});
    });
  });
}
