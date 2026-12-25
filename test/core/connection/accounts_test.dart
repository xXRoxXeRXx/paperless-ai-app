import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/background/app_locks.dart';
import 'package:paperless_ai/core/upload/account_data_guard.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/chat_history/chat_history_store.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/logging/app_log.dart';
import 'package:paperless_ai/core/upload/upload_queue_store.dart';
import 'package:paperless_ai/core/upload/watched_folder_store.dart';
import 'package:paperless_ai/features/upload/presentation/upload_controller.dart';
import 'package:paperless_ai/features/upload/data/upload_ids.dart';
import 'package:paperless_ai/features/documents/presentation/document_selection.dart';

import '../../support/fake_account_stores.dart';
import '../../support/fake_app_log_store.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_preference_store.dart';
import '../../support/fake_share_service.dart';
import '../../support/test_container.dart';
import '../../support/sign_in.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeInstance instance;
  late FakeCredentialStore store;
  late FakeAccountStores accountStores;
  late FakePreferenceStore preferences;
  late FakeAppLogStore logs;
  late FakeShareService share;

  final url = InstanceUrl.parse(FakeInstance.baseUrl);

  setUp(() {
    instance = FakeInstance();
    // Signed in as anna with a single-account version of the app.
    store = FakeCredentialStore(fakeInstanceCredentials);
    accountStores = FakeAccountStores();
    preferences = FakePreferenceStore();
    logs = FakeAppLogStore();
    share = FakeShareService();
  });

  ProviderContainer makeContainer() => testContainer(
    instance: instance,
    store: store,
    accountStores: accountStores,
    preferences: preferences,
    logs: logs,
    share: share,
  );

  ConnectionController controllerOf(ProviderContainer c) =>
      c.read(connectionControllerProvider.notifier);

  Connected connectedOf(ProviderContainer c) =>
      c.read(connectionControllerProvider).value! as Connected;

  /// Starts with anna's Account and signs in as alex alongside it.
  Future<ProviderContainer> withSecondAccount() async {
    final container = makeContainer();
    await container.read(connectionControllerProvider.future);
    await signInWithPassword(
      container,
      settings: ConnectionSettings(url),
      username: FakeInstance.validUsername,
      password: FakeInstance.validPassword,
    );
    return container;
  }

  test('signing in while connected adds an Account and makes it active, '
      'keeping the first', () async {
    final container = await withSecondAccount();

    final status = connectedOf(container);
    expect(status.account.username, FakeInstance.validUsername);
    expect(status.account.id, isNot(Account.legacyId));
    expect(
      [for (final a in status.accounts) a.id],
      [Account.legacyId, status.account.id],
    );
    expect(store.accounts.accounts, hasLength(2));
    expect(store.accounts.activeId, status.account.id);
    expect(instance.keys.containsKey(FakeInstance.validKey), isTrue);
  });

  test('signing in to another Account deletes the files handed to other '
      'apps, which belong to the Account left', () async {
    final container = makeContainer();
    await container.read(connectionControllerProvider.future);
    expect(share.clears, 0);

    await signInWithPassword(
      container,
      settings: ConnectionSettings(url),
      username: FakeInstance.validUsername,
      password: FakeInstance.validPassword,
    );

    expect(share.clears, 1);
  });

  test('signing out of the last Account while an upload runs writes no '
      'Account data once it is deleted', () async {
    final container = makeContainer();
    container.listen(uploadControllerProvider, (_, _) {});
    await container.read(connectionControllerProvider.future);
    await container.read(capabilitiesProvider.future);
    instance.uploadGate = Completer<void>();
    final bytes = Uint8List.fromList([1, 2, 3]);
    await container.read(uploadControllerProvider.notifier).enqueue([
      UploadFile(
        name: 'Letter.pdf',
        mimeType: 'application/pdf',
        length: bytes.length,
        openRead: () => Stream.value(bytes),
      ),
    ]);
    await pumpEventQueue();
    expect(
      container.read(uploadControllerProvider).items.single.stage,
      UploadStage.sending,
    );

    // The upload finishes while the local data is being deleted.
    share.holdClear = Completer<void>();
    final signingOut = controllerOf(container).disconnect();
    await pumpEventQueue();
    expect(share.clears, 1);
    instance.uploadGate!.complete();
    await pumpEventQueue();
    share.holdClear!.complete();
    await signingOut;
    await pumpEventQueue();

    expect(
      container.read(connectionControllerProvider).value,
      isA<Disconnected>(),
    );
    expect(
      await UploadQueueStore(preferences, accountId: Account.legacyId).read(),
      isEmpty,
    );
    expect(store.accounts.accounts, isEmpty);
  });

  test('signing in again as the same user at the same Instance replaces '
      'that Account and revokes its earlier key', () async {
    final container = await withSecondAccount();
    final first = connectedOf(container).account;

    await signInWithPassword(
      container,
      settings: ConnectionSettings(url),
      username: FakeInstance.validUsername,
      password: FakeInstance.validPassword,
    );

    final again = connectedOf(container).account;
    expect(again.id, first.id);
    expect(again.credentials.apiKey, isNot(first.credentials.apiKey));
    expect(store.accounts.accounts, hasLength(2));
    expect(instance.keys.containsKey(first.credentials.apiKey), isFalse);
  });

  test('signing in again as the same user leaves the API Key they pasted '
      'for the replaced Account valid on the Instance', () async {
    const pastedKey = 'pai_cccc3333_P4st3dP4st3dP4st3dP4st3d';
    instance.keys[pastedKey] = const FakeApiKey(
      username: FakeInstance.validUsername,
    );
    final container = makeContainer();
    await container.read(connectionControllerProvider.future);
    await controllerOf(container).connect(
      Credentials(url: url, apiKey: pastedKey, keyOrigin: KeyOrigin.pasted),
    );
    final first = connectedOf(container).account;

    await signInWithPassword(
      container,
      settings: ConnectionSettings(url),
      username: FakeInstance.validUsername,
      password: FakeInstance.validPassword,
    );

    final again = connectedOf(container).account;
    expect(again.id, first.id);
    expect(again.credentials.apiKey, isNot(pastedKey));
    expect(again.credentials.keyOrigin, KeyOrigin.issued);
    expect(instance.keys.containsKey(pastedKey), isTrue);
    expect(
      instance.requests.where(
        (r) => r.method == 'DELETE' && r.uri.path == '/api/auth/token',
      ),
      isEmpty,
    );
  });

  test('switching Accounts connects with the other key without a network '
      "call, and the app then uses that Account's local data", () async {
    final container = await withSecondAccount();
    final alex = connectedOf(container).account;
    accountStores.historyOf(Account.legacyId).records['anna-chat'] = '{}';
    instance.requests.clear();

    await controllerOf(container).switchAccount(Account.legacyId);

    final status = connectedOf(container);
    expect(status.account.id, Account.legacyId);
    expect(status.credentials.apiKey, FakeInstance.validKey);
    expect(store.accounts.activeId, Account.legacyId);
    expect(instance.requests, isEmpty);
    expect(await container.read(chatHistoryStoreProvider).readAll(), ['{}']);
    expect(
      container.read(uploadQueueStoreProvider).key,
      isNot(UploadQueueStore(preferences, accountId: alex.id).key),
    );
  });

  test('signing out of the active Account revokes only its key, wipes only '
      'its data and continues with the remaining Account', () async {
    final container = await withSecondAccount();
    final alex = connectedOf(container).account;
    accountStores.historyOf(alex.id).records['alex-chat'] = '{}';
    accountStores.historyOf(Account.legacyId).records['anna-chat'] = '{}';
    logs.entries.add(
      AppLogEntry(
        timestamp: DateTime.utc(2026, 12, 1),
        level: AppLogLevel.info,
        tag: 'app',
        message: 'kept',
      ),
    );

    await controllerOf(container).disconnect();

    final status = connectedOf(container);
    expect(status.account.id, Account.legacyId);
    expect(status.accounts.map((a) => a.id), [Account.legacyId]);
    expect(store.accounts.accounts.single.id, Account.legacyId);
    expect(store.accounts.activeId, Account.legacyId);
    expect(instance.keys.containsKey(alex.credentials.apiKey), isFalse);
    expect(instance.keys.containsKey(FakeInstance.validKey), isTrue);
    expect(accountStores.historyOf(alex.id).records, isEmpty);
    expect(accountStores.cacheOf(alex.id).clears, 1);
    expect(accountStores.uploadStagingOf(alex.id).clears, 1);
    expect(accountStores.historyOf(Account.legacyId).records, isNotEmpty);
    expect(accountStores.cacheOf(Account.legacyId).clears, 0);
    // Logs are device-wide: they go only with the last Account.
    expect(logs.entries, isNotEmpty);
  });

  test('signing out takes the Account off the device first, then deletes '
      'its uploads and Watched Folders under its data lock, so a background '
      'run still at work writes none of it back', () async {
    final locks = InProcessAppLocks();
    final container = testContainer(
      instance: instance,
      store: store,
      accountStores: accountStores,
      preferences: preferences,
      logs: logs,
      share: share,
      locks: locks,
    );
    await container.read(connectionControllerProvider.future);
    await signInWithPassword(
      container,
      settings: ConnectionSettings(url),
      username: FakeInstance.validUsername,
      password: FakeInstance.validPassword,
    );
    final alex = connectedOf(container).account;
    // A background run writes to alex's data right now.
    final writing = Completer<void>();
    final running = locks.hold(accountDataLock(alex.id), () => writing.future);

    final signingOut = controllerOf(container).disconnect();
    await pumpEventQueue();

    expect(store.accounts.accounts.map((a) => a.id), [Account.legacyId]);
    expect(accountStores.uploadStagingOf(alex.id).clears, 0);
    writing.complete();
    await Future.wait([running, signingOut]);
    expect(accountStores.uploadStagingOf(alex.id).clears, 1);
  });

  test('signing out finishes and deletes the uploads and Watched Folders '
      'when their lock cannot be created', () async {
    // A file where the directory of the locks should be.
    final temp = Directory.systemTemp.createTempSync('locks');
    addTearDown(() => temp.deleteSync(recursive: true));
    final blocked = File('${temp.path}/locks')..writeAsStringSync('');
    final container = testContainer(
      instance: instance,
      store: store,
      accountStores: accountStores,
      preferences: preferences,
      logs: logs,
      share: share,
      locks: FileAppLocks(
        directory: () async => Directory(blocked.path),
        retryEvery: const Duration(milliseconds: 1),
        maxFailures: 3,
      ),
    );
    await container.read(connectionControllerProvider.future);
    final queue = UploadQueueStore(preferences, accountId: Account.legacyId);
    await queue.write([
      const PersistedUploadItem(
        id: 'u1',
        fileName: 'Letter.pdf',
        kind: PersistedUploadKind.waiting,
        createdAtMs: 0,
      ),
    ]);
    await accountStores
        .watchedFoldersOf(Account.legacyId)
        .update(
          (state) => state.copyWith(
            folders: [
              const WatchedFolder(
                id: 'f1',
                uri: 'content://scans',
                name: 'Scans',
              ),
            ],
          ),
        );

    await controllerOf(container).disconnect();

    expect(store.accounts.accounts, isEmpty);
    expect(await queue.read(), isEmpty);
    expect(accountStores.uploadStagingOf(Account.legacyId).clears, 1);
    expect(
      (await accountStores.watchedFoldersOf(Account.legacyId).read()).folders,
      isEmpty,
    );
  });

  test(
    'first launch after an install wipes the data of every Account',
    () async {
      preferences = FakePreferenceStore.freshInstall();
      store.accounts = AccountList(
        accounts: [
          Account(id: Account.legacyId, credentials: fakeInstanceCredentials),
          Account(id: 'b2', credentials: fakeInstanceCredentials),
        ],
        activeId: 'b2',
      );
      accountStores.historyOf('b2').records['chat'] = '{}';

      final status = await makeContainer().read(
        connectionControllerProvider.future,
      );

      expect(status, isA<Disconnected>());
      expect(store.accounts.accounts, isEmpty);
      expect(accountStores.historyOf('b2').records, isEmpty);
      expect(accountStores.cacheOf(Account.legacyId).clears, 1);
      expect(accountStores.cacheOf('b2').clears, 1);
    },
  );

  test('remembers who the active Account belongs to once the Instance '
      'reported it', () async {
    instance.keys[FakeInstance.validKey] = const FakeApiKey(
      username: 'anna',
      displayName: 'Anna Schmidt',
    );
    final container = makeContainer();

    await container.read(capabilitiesProvider.future);

    final stored = store.accounts.active!;
    expect(stored.username, 'anna');
    expect(stored.displayName, 'Anna Schmidt');
    expect(stored.credentials.apiKey, FakeInstance.validKey);
  });

  test('switching Accounts forgets the Document opened from the list, '
      'which belongs to the other Instance', () async {
    final container = await withSecondAccount();
    final subscription = container.listen(documentSelectionProvider, (_, _) {});
    addTearDown(subscription.close);
    container.read(documentSelectionProvider.notifier).open(42);

    await controllerOf(container).switchAccount(Account.legacyId);

    expect(container.read(documentSelectionProvider), isNull);
  });

  test('a file still being staged when the Account switches is not added '
      'to the next Account', () async {
    final container = await withSecondAccount();
    final alex = connectedOf(container).account;
    final subscription = container.listen(uploadControllerProvider, (_, _) {});
    addTearDown(subscription.close);
    final staging = accountStores.uploadStagingOf(alex.id)
      ..holdStaging = Completer<void>();
    final bytes = Uint8List.fromList([1, 2, 3]);
    final adding = container.read(uploadControllerProvider.notifier).enqueue([
      UploadFile(
        name: 'Letter.pdf',
        mimeType: 'application/pdf',
        length: bytes.length,
        openRead: () => Stream.value(bytes),
      ),
    ]);
    await pumpEventQueue();

    await controllerOf(container).switchAccount(Account.legacyId);
    staging.holdStaging!.complete();
    await adding;
    await pumpEventQueue();

    expect(container.read(uploadControllerProvider).items, isEmpty);
    expect(await container.read(uploadQueueStoreProvider).read(), isEmpty);
    expect(staging.files, isEmpty);
  });

  test('an Account switch while several files are being staged leaves '
      'none of them behind', () async {
    final container = await withSecondAccount();
    final alex = connectedOf(container).account;
    final subscription = container.listen(uploadControllerProvider, (_, _) {});
    addTearDown(subscription.close);
    final staging = accountStores.uploadStagingOf(alex.id);
    final first = Uint8List.fromList([1, 2, 3]);
    final secondBytes = StreamController<Uint8List>();
    final adding = container.read(uploadControllerProvider.notifier).enqueue([
      UploadFile(
        name: 'Letter.pdf',
        mimeType: 'application/pdf',
        length: first.length,
        openRead: () => Stream.value(first),
      ),
      UploadFile(
        name: 'Invoice.pdf',
        mimeType: 'application/pdf',
        length: 3,
        openRead: () => secondBytes.stream,
      ),
    ]);
    await pumpEventQueue();
    expect(staging.files, hasLength(1));

    await controllerOf(container).switchAccount(Account.legacyId);
    secondBytes.add(Uint8List.fromList([4, 5, 6]));
    await secondBytes.close();
    await adding;
    await pumpEventQueue();

    expect(staging.files, isEmpty);
    expect(container.read(uploadControllerProvider).items, isEmpty);
  });

  group('an Account switch during upload work', () {
    // Both Accounts name their next item the same, so work still running
    // for the Account switched from would find the other Account's item.
    // Real ids are random; this makes a missed switch visible.
    ProviderContainer makeSameIdContainer() => testContainer(
      instance: instance,
      store: store,
      accountStores: accountStores,
      preferences: preferences,
      logs: logs,
      overrides: [uploadIdsProvider.overrideWithValue(_SameItemIds())],
    );

    UploadFile letter() {
      final bytes = Uint8List.fromList([1, 2, 3]);
      return UploadFile(
        name: 'Letter.pdf',
        mimeType: 'application/pdf',
        length: bytes.length,
        openRead: () => Stream.value(bytes),
      );
    }

    UploadController uploads(ProviderContainer c) =>
        c.read(uploadControllerProvider.notifier);

    UploadItem onlyItem(ProviderContainer c) =>
        c.read(uploadControllerProvider).items.single;

    /// Starts with anna's Account holding one upload that is still
    /// processing, then signs in as alex alongside it.
    Future<(ProviderContainer, UploadItem)> annaProcessingThenAlex() async {
      final container = makeSameIdContainer();
      container.listen(uploadControllerProvider, (_, _) {});
      await container.read(connectionControllerProvider.future);
      await container.read(capabilitiesProvider.future);
      await uploads(container).enqueue([letter()]);
      await pumpEventQueue();
      final annas = onlyItem(container);
      expect(annas.stage, UploadStage.processing);
      await signInWithPassword(
        container,
        settings: ConnectionSettings(url),
        username: FakeInstance.validUsername,
        password: FakeInstance.validPassword,
      );
      await container.read(capabilitiesProvider.future);
      await pumpEventQueue();
      expect(container.read(uploadControllerProvider).items, isEmpty);
      return (container, annas);
    }

    /// Switches back to anna's Account and lets her queue restore.
    Future<void> switchToAnna(ProviderContainer container) async {
      await controllerOf(container).switchAccount(Account.legacyId);
      container.read(uploadControllerProvider);
      await pumpEventQueue();
    }

    Future<void> expectAnnaUntouched(
      ProviderContainer container,
      UploadItem annas,
    ) async {
      expect(connectedOf(container).account.id, Account.legacyId);
      final item = onlyItem(container);
      expect(item.stage, UploadStage.processing);
      expect(item.storedDocumentId, annas.storedDocumentId);
      final stored = await container.read(uploadQueueStoreProvider).read();
      expect(stored.single.documentId, annas.storedDocumentId);
      expect(stored.single.kind, PersistedUploadKind.processing);
    }

    test("a running upload leaves the next Account's queue and store "
        'untouched', () async {
      final (container, annas) = await annaProcessingThenAlex();
      instance.uploadGate = Completer<void>();
      await uploads(container).enqueue([letter()]);
      await pumpEventQueue();
      expect(onlyItem(container).stage, UploadStage.sending);

      await switchToAnna(container);
      instance.uploadGate!.complete();
      await pumpEventQueue();

      await expectAnnaUntouched(container, annas);
    });

    test("a running Processing Status check leaves the next Account's queue "
        'and store untouched', () async {
      final (container, annas) = await annaProcessingThenAlex();
      await uploads(container).enqueue([letter()]);
      await pumpEventQueue();
      final alexs = onlyItem(container);
      expect(alexs.stage, UploadStage.processing);

      final hold = Completer<void>();
      instance.holdRequest = (request) =>
          request.uri.path == '/api/documents/${alexs.storedDocumentId}'
          ? hold.future
          : null;
      final checking = uploads(container).checkStatusNow();
      await pumpEventQueue();

      await switchToAnna(container);
      instance.setStatus(alexs.storedDocumentId!, 'processed');
      hold.complete();
      await checking;
      await pumpEventQueue();

      await expectAnnaUntouched(container, annas);
      // Anna's own checks still run once the stale one is dropped.
      instance.setStatus(annas.storedDocumentId!, 'processed');
      await uploads(container).checkStatusNow();
      expect(onlyItem(container).stage, UploadStage.processed);
    });
  });
}

class _SameItemIds implements UploadIds {
  var _keys = 0;

  @override
  String newItemId() => 'item';

  @override
  String newIdempotencyKey() => 'key-${++_keys}';
}
