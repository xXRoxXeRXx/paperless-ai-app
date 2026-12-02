import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/chat_history/chat_history_store.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/logging/app_log.dart';
import 'package:paperless_ai/core/upload/upload_queue_store.dart';
import 'package:paperless_ai/features/upload/presentation/upload_controller.dart';
import 'package:paperless_ai/features/documents/presentation/document_selection.dart';

import '../../support/fake_account_stores.dart';
import '../../support/fake_app_log_store.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_preference_store.dart';
import '../../support/test_container.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeInstance instance;
  late FakeCredentialStore store;
  late FakeAccountStores accountStores;
  late FakePreferenceStore preferences;
  late FakeAppLogStore logs;

  final url = InstanceUrl.parse(FakeInstance.baseUrl);

  setUp(() {
    instance = FakeInstance();
    // Signed in as anna with a single-account version of the app.
    store = FakeCredentialStore(fakeInstanceCredentials);
    accountStores = FakeAccountStores();
    preferences = FakePreferenceStore();
    logs = FakeAppLogStore();
  });

  ProviderContainer makeContainer() => testContainer(
    instance: instance,
    store: store,
    accountStores: accountStores,
    preferences: preferences,
    logs: logs,
  );

  ConnectionController controllerOf(ProviderContainer c) =>
      c.read(connectionControllerProvider.notifier);

  Connected connectedOf(ProviderContainer c) =>
      c.read(connectionControllerProvider).value! as Connected;

  /// Starts with anna's Account and signs in as alex alongside it.
  Future<ProviderContainer> withSecondAccount() async {
    final container = makeContainer();
    await container.read(connectionControllerProvider.future);
    await controllerOf(container).signIn(
      url: url,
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

  test('signing in again as the same user at the same Instance replaces '
      'that Account and revokes its earlier key', () async {
    final container = await withSecondAccount();
    final first = connectedOf(container).account;

    await controllerOf(container).signIn(
      url: url,
      username: FakeInstance.validUsername,
      password: FakeInstance.validPassword,
    );

    final again = connectedOf(container).account;
    expect(again.id, first.id);
    expect(again.credentials.apiKey, isNot(first.credentials.apiKey));
    expect(store.accounts.accounts, hasLength(2));
    expect(instance.keys.containsKey(first.credentials.apiKey), isFalse);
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
}
