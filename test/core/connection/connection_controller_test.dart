import 'dart:async';
import 'dart:io' show HttpDate;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_sign_in.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/session_info.dart';
import 'package:paperless_ai/core/install/install_marker.dart';
import 'package:paperless_ai/core/logging/app_log.dart';
import 'package:paperless_ai/core/search_history/search_history_store.dart';
import 'package:paperless_ai/core/page_edits/pending_page_edits_store.dart';
import 'package:paperless_ai/core/upload/upload_library_store.dart';
import 'package:paperless_ai/core/upload/upload_queue_store.dart';

import '../../support/client_certificates.dart';
import '../../support/fake_app_cache.dart';
import '../../support/fake_app_lock.dart';
import '../../support/fake_app_log_store.dart';
import '../../support/fake_chat_history_store.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/retry_after_adapter.dart';
import '../../support/fake_preference_store.dart';
import '../../support/fake_share_service.dart';
import '../../support/fake_upload_staging_store.dart';
import '../../support/test_container.dart';
import '../../support/sign_in.dart';

void main() {
  late FakeInstance instance;
  late FakeCredentialStore store;
  late FakeAppCache cache;
  late FakeShareService share;
  late FakeChatHistoryStore history;
  late FakePreferenceStore preferences;
  late FakeUploadStagingStore uploadStaging;
  late FakeAppLogStore logs;

  final credentials = Credentials(
    url: InstanceUrl.parse(FakeInstance.baseUrl),
    apiKey: FakeInstance.validKey,
  );

  final pastedCredentials = Credentials(
    url: credentials.url,
    apiKey: credentials.apiKey,
    keyOrigin: KeyOrigin.pasted,
  );

  ProviderContainer makeContainer() => testContainer(
    instance: instance,
    store: store,
    cache: cache,
    share: share,
    history: history,
    preferences: preferences,
    uploadStaging: uploadStaging,
    logs: logs,
  );

  bool isSignOutRequest(RequestOptions request) =>
      request.method == 'DELETE' && request.uri.path == '/api/auth/token';

  void expectIssuedKeyRevoked() {
    final signOutRequest = instance.requests.singleWhere(isSignOutRequest);
    final issuedKey = signOutRequest.headers['x-api-key'];
    expect(issuedKey, isA<String>());
    expect(issuedKey, isNotEmpty);
    expect(instance.keys.containsKey(issuedKey), isFalse);
    expect(store.stored, isNull);
  }

  setUp(() {
    instance = FakeInstance();
    store = FakeCredentialStore();
    cache = FakeAppCache();
    share = FakeShareService();
    history = FakeChatHistoryStore();
    preferences = FakePreferenceStore();
    uploadStaging = FakeUploadStagingStore();
    logs = FakeAppLogStore();
  });

  test('starts disconnected when nothing is stored', () async {
    final container = makeContainer();

    final status = await container.read(connectionControllerProvider.future);

    expect(status, isA<Disconnected>());
  });

  test(
    'starts connected from stored credentials without a network call',
    () async {
      store.stored = credentials;
      final container = makeContainer();

      final status = await container.read(connectionControllerProvider.future);

      expect(status, isA<Connected>());
      expect((status as Connected).credentials.url, credentials.url);
      expect(instance.requests, isEmpty);
      expect(container.read(instanceClientProvider), isNotNull);
    },
  );

  test(
    'the client measures an HTTP-date Retry-After against nowProvider',
    () async {
      store.stored = credentials;
      final clock = FakeClock();
      final container = testContainer(
        httpAdapter: RetryAfterAdapter(
          HttpDate.format(clock.now.add(const Duration(seconds: 90))),
        ),
        store: store,
        clock: clock,
      );
      await container.read(connectionControllerProvider.future);

      await expectLater(
        container.read(instanceClientProvider)!.getJson('/api/documents'),
        throwsA(
          isA<RateLimitedError>().having(
            (e) => e.retryAfter,
            'retryAfter',
            const Duration(seconds: 90),
          ),
        ),
      );
    },
  );

  test('first launch after an install wipes leftover credentials, cache, '
      'chat history, Recent Searches, pending uploads and logs', () async {
    preferences = FakePreferenceStore.freshInstall();
    store.stored = credentials;
    history.records['archive-1'] = '{}';
    await SearchHistoryStore(preferences).write(SearchKind.keyword, ['tax']);
    await SearchHistoryStore(preferences).write(SearchKind.semantic, ['lease']);
    await PendingPageEditsStore(preferences)
        .add(const PendingPageEdit(documentId: 1));
    await UploadLibraryStore(preferences)
        .write(const UploadLibrary(id: 2, name: 'Company'));
    await UploadQueueStore(preferences).write(const [
      PersistedUploadItem(
        id: 'u1',
        fileName: 'Letter.pdf',
        kind: PersistedUploadKind.processing,
        createdAtMs: 1000,
        documentId: 1000,
      ),
    ]);
    logs.entries.add(
      AppLogEntry(
        timestamp: DateTime.utc(2026, 11, 29, 12),
        level: AppLogLevel.info,
        tag: 'app',
        message: 'previous install',
      ),
    );
    final container = makeContainer();

    final status = await container.read(connectionControllerProvider.future);

    expect(status, isA<Disconnected>());
    expect(store.stored, isNull);
    expect(cache.clears, 1);
    expect(share.clears, 1);
    expect(history.records, isEmpty);
    expect(await UploadQueueStore(preferences).read(), isEmpty);
    expect(await UploadLibraryStore(preferences).read(), isNull);
    expect(await PendingPageEditsStore(preferences).read(), isEmpty);
    expect(
      await SearchHistoryStore(preferences).read(SearchKind.keyword),
      isEmpty,
    );
    expect(
      await SearchHistoryStore(preferences).read(SearchKind.semantic),
      isEmpty,
    );
    expect(uploadStaging.clears, 1);
    expect(logs.entries, isEmpty);
    expect(logs.clears, 1);
    expect(await InstallMarker(preferences).hasLaunched(), isTrue);
  });

  test('later launches keep the stored credentials', () async {
    store.stored = credentials;
    preferences = FakePreferenceStore.freshInstall();
    await makeContainer().read(connectionControllerProvider.future);
    store.stored = credentials;

    final status = await makeContainer().read(
      connectionControllerProvider.future,
    );

    expect(status, isA<Connected>());
    expect(cache.clears, 1);
    expect(share.clears, 1);
  });

  test('checkInstance verifies reachability, version and setup without '
      'authenticating or storing credentials', () async {
    final container = makeContainer();
    await container.read(connectionControllerProvider.future);

    final type = await container
        .read(connectionControllerProvider.notifier)
        .checkInstance(ConnectionSettings(credentials.url));

    expect(type, InstanceType.paperlessAi);
    expect(instance.requests.single.uri.path, '/api/session');
    expect(instance.requests.single.headers.containsKey('x-api-key'), isFalse);
    expect(store.stored, isNull);
    expect(
      container.read(connectionControllerProvider).value,
      isA<Disconnected>(),
    );
  });

  test('checkInstance rejects an Instance older than 4.8.0', () async {
    instance.version = '4.7.0';
    final container = makeContainer();
    await container.read(connectionControllerProvider.future);

    await expectLater(
      container
          .read(connectionControllerProvider.notifier)
          .checkInstance(ConnectionSettings(credentials.url)),
      throwsA(
        isA<UnsupportedVersionError>()
            .having((e) => e.found, 'found', '4.7.0')
            .having((e) => e.minimum, 'minimum', '4.8.0'),
      ),
    );
  });

  test('connecting with a valid key stores the credentials', () async {
    final container = makeContainer();
    await container.read(connectionControllerProvider.future);

    await container
        .read(connectionControllerProvider.notifier)
        .connect(credentials);

    final status = container.read(connectionControllerProvider).value;
    expect(status, isA<Connected>());
    expect((status as Connected).session?.archive?.mode, ArchiveMode.builtIn);
    expect(store.stored?.apiKey, FakeInstance.validKey);
    expect(store.stored?.url, credentials.url);
  });

  test('the legacy global key of 4.5 is accepted', () async {
    instance.keys[FakeInstance.validKey] = const FakeApiKey.legacy();
    final container = makeContainer();
    await container.read(connectionControllerProvider.future);

    await container
        .read(connectionControllerProvider.notifier)
        .connect(credentials);

    expect(store.stored, isNotNull);
  });

  final failures = <String, (void Function(FakeInstance), Matcher)>{
    'invalid or expired key': ((f) => f.keys.clear(), isA<UnauthorizedError>()),
    'missing read permission': (
      (f) => f.keys[FakeInstance.validKey] = const FakeApiKey(
        scopes: {'chat', 'upload'},
      ),
      isA<MissingScopeError>().having(
        (e) => e.scope,
        'scope',
        ApiKeyScope.read,
      ),
    ),
    'rate limited': (
      (f) => f.keys[FakeInstance.validKey] = const FakeApiKey(
        rateLimited: true,
        retryAfterSeconds: 30,
      ),
      isA<RateLimitedError>().having(
        (e) => e.retryAfter,
        'retryAfter',
        const Duration(seconds: 30),
      ),
    ),
    'Instance older than 4.8.0': (
      (f) => f.version = '4.7.0',
      isA<UnsupportedVersionError>()
          .having((e) => e.found, 'found', '4.7.0')
          .having((e) => e.minimum, 'minimum', '4.8.0'),
    ),
    'Instance not set up': (
      (f) => f.setupRequired = true,
      isA<InstanceNotSetUpError>(),
    ),
    'not a Paperless-AI Instance': (
      (f) => f.notPaperlessAi = true,
      isA<NotPaperlessAiError>(),
    ),
    'internal error': ((f) => f.serverErrorStatus = 503, isA<InternalError>()),
    'timeout': (
      (f) => f.networkFailure = FakeNetworkFailure.timeout,
      isA<TimeoutError>(),
    ),
  };

  failures.forEach((name, spec) {
    final (configure, matcher) = spec;
    test('connect with a pasted key fails with $name, stores nothing and '
        'never revokes the key', () async {
      configure(instance);
      final container = makeContainer();
      await container.read(connectionControllerProvider.future);

      await expectLater(
        container
            .read(connectionControllerProvider.notifier)
            .connect(pastedCredentials),
        throwsA(matcher),
      );

      expect(store.stored, isNull);
      expect(
        container.read(connectionControllerProvider).value,
        isA<Disconnected>(),
      );
      expect(instance.requests.any(isSignOutRequest), isFalse);
    });
  });

  test('disconnect deletes credentials, cached data, chat history, Recent '
      'Searches and the uploads kept for the next start', () async {
    store.stored = credentials;
    history.records['archive-1'] = '{}';
    await SearchHistoryStore(preferences).write(SearchKind.keyword, ['tax']);
    await SearchHistoryStore(preferences).write(SearchKind.semantic, ['lease']);
    await PendingPageEditsStore(preferences)
        .add(const PendingPageEdit(documentId: 1));
    await UploadLibraryStore(preferences)
        .write(const UploadLibrary(id: 2, name: 'Company'));
    await UploadQueueStore(preferences).write(const [
      PersistedUploadItem(
        id: 'u1',
        fileName: 'Letter.pdf',
        kind: PersistedUploadKind.processing,
        createdAtMs: 1000,
        documentId: 1000,
      ),
    ]);
    final container = makeContainer();
    await container.read(connectionControllerProvider.future);

    await container.read(connectionControllerProvider.notifier).disconnect();

    expect(store.stored, isNull);
    expect(cache.clears, 1);
    expect(share.clears, 1);
    expect(history.records, isEmpty);
    expect(await UploadQueueStore(preferences).read(), isEmpty);
    expect(await UploadLibraryStore(preferences).read(), isNull);
    expect(await PendingPageEditsStore(preferences).read(), isEmpty);
    expect(
      await SearchHistoryStore(preferences).read(SearchKind.keyword),
      isEmpty,
    );
    expect(
      await SearchHistoryStore(preferences).read(SearchKind.semantic),
      isEmpty,
    );
    expect(uploadStaging.clears, 1);
    expect(
      container.read(connectionControllerProvider).value,
      isA<Disconnected>(),
    );
    expect(container.read(instanceClientProvider), isNull);
  });

  group('rememberUser', () {
    const bobKey = 'pai_bbbb2222_B0bB0bB0bB0bB0bB0bB0bB0b';

    /// Anna (active) and Bob, as last seen.
    void storeTwoAccounts() => store.accounts = AccountList(
      accounts: [
        Account(
          id: 'a1',
          credentials: credentials,
          username: 'anna',
          displayName: 'Anna Schmidt',
        ),
        Account(
          id: 'b2',
          credentials: Credentials(url: credentials.url, apiKey: bobKey),
          username: 'bob',
        ),
      ],
      activeId: 'a1',
    );

    test('whether chat is available is kept until told otherwise', () async {
      storeTwoAccounts();
      final container = makeContainer();
      await container.read(connectionControllerProvider.future);
      final controller = container.read(connectionControllerProvider.notifier);
      const bob = SessionUser(username: 'bob');

      await controller.rememberUser('b2', bob, hasChat: true);
      await controller.rememberUser('b2', const SessionUser(username: 'bobby'));
      expect(store.accounts.byId('b2')!.hasChat, isTrue);
      expect(
        Account.tryParse(store.accounts.byId('b2')!.toJson())!.hasChat,
        isTrue,
      );

      await controller.rememberUser('b2', bob, hasChat: false);
      expect(store.accounts.byId('b2')!.hasChat, isFalse);
    });

    test('a new name of the active Account reaches Connected', () async {
      storeTwoAccounts();
      final container = makeContainer();
      await container.read(connectionControllerProvider.future);

      await container
          .read(connectionControllerProvider.notifier)
          .rememberUser(
            'a1',
            const SessionUser(username: 'anna', displayName: 'Anna S.'),
          );

      final status =
          container.read(connectionControllerProvider).value! as Connected;
      expect(status.account.displayName, 'Anna S.');
      expect(status.accounts.map((a) => a.displayName), ['Anna S.', null]);
      expect(store.accounts.active!.displayName, 'Anna S.');
    });

    test('a new name of another Account reaches Connected.accounts and '
        'keeps the active one', () async {
      storeTwoAccounts();
      final container = makeContainer();
      await container.read(connectionControllerProvider.future);

      await container
          .read(connectionControllerProvider.notifier)
          .rememberUser(
            'b2',
            const SessionUser(username: 'bob', displayName: 'Bob Meyer'),
          );

      final status =
          container.read(connectionControllerProvider).value! as Connected;
      expect(status.account.id, 'a1');
      expect(status.account.displayName, 'Anna Schmidt');
      expect(status.accounts.map((a) => a.displayName), [
        'Anna Schmidt',
        'Bob Meyer',
      ]);
    });

    test('keeps the session read during the connection check', () async {
      final container = makeContainer();
      await container.read(connectionControllerProvider.future);
      await container
          .read(connectionControllerProvider.notifier)
          .connect(credentials);
      final connected =
          container.read(connectionControllerProvider).value! as Connected;
      expect(connected.session, isNotNull);

      await container
          .read(connectionControllerProvider.notifier)
          .rememberUser(
            connected.account.id,
            const SessionUser(username: 'renamed', displayName: 'Renamed'),
          );

      final status =
          container.read(connectionControllerProvider).value! as Connected;
      expect(status.account.username, 'renamed');
      expect(status.session, same(connected.session));
    });

    test('an unchanged user changes no state', () async {
      storeTwoAccounts();
      final container = makeContainer();
      await container.read(connectionControllerProvider.future);
      var notified = 0;
      container.listen(connectionControllerProvider, (_, _) => notified++);

      await container
          .read(connectionControllerProvider.notifier)
          .rememberUser(
            'a1',
            const SessionUser(username: 'anna', displayName: 'Anna Schmidt'),
          );

      expect(notified, 0);
    });

    test('a new name keeps the Instance client', () async {
      storeTwoAccounts();
      final container = makeContainer();
      await container.read(connectionControllerProvider.future);
      final client = container.read(instanceClientProvider);
      container.listen(instanceClientProvider, (_, _) {});

      await container
          .read(connectionControllerProvider.notifier)
          .rememberUser(
            'a1',
            const SessionUser(username: 'anna', displayName: 'Anna S.'),
          );

      expect(container.read(instanceClientProvider), same(client));
    });
  });

  test('a sign-in with a Client Certificate presents it in every request, '
      'keeps it with the Account, and signing out removes it', () async {
    final certificate = await testClientCertificate();
    final presented = <ClientCertificate?>[];
    final container = testContainer(
      instance: instance,
      store: store,
      presentedCertificates: presented,
    );
    await container.read(connectionControllerProvider.future);
    final controller = container.read(connectionControllerProvider.notifier);

    final settings = ConnectionSettings(
      credentials.url,
      clientCertificate: certificate,
    );
    final type = await controller.checkInstance(settings);
    await signInWithPassword(
      container,
      settings: settings,
      username: FakeInstance.validUsername,
      password: FakeInstance.validPassword,
    );
    container.read(instanceClientProvider);

    expect(type, InstanceType.paperlessAi);
    expect(presented, isNotEmpty);
    expect(presented, everyElement(same(certificate)));
    expect(store.stored!.clientCertificate, same(certificate));

    await controller.disconnect();

    expect(store.accounts.accounts, isEmpty);
  });

  group('disconnect Instance sign-out', () {
    test('leaves a pasted API Key valid on the Instance and only removes it '
        'from the device', () async {
      store.stored = Credentials(
        url: InstanceUrl.parse(FakeInstance.baseUrl),
        apiKey: FakeInstance.validKey,
        keyOrigin: KeyOrigin.pasted,
      );
      final container = makeContainer();
      await container.read(connectionControllerProvider.future);

      await container.read(connectionControllerProvider.notifier).disconnect();

      expect(instance.requests.where(isSignOutRequest), isEmpty);
      expect(instance.keys.containsKey(FakeInstance.validKey), isTrue);
      expect(store.stored, isNull);
      expect(
        container.read(connectionControllerProvider).value,
        isA<Disconnected>(),
      );
    });

    test('revokes the API Key of an Account stored before Key Origins '
        'existed', () async {
      final legacy = Account.tryParse({
        'id': Account.legacyId,
        'url': FakeInstance.baseUrl,
        'apiKey': FakeInstance.validKey,
        'instanceType': 'paperlessAi',
      })!;
      store.accounts = AccountList(
        accounts: [legacy],
        activeId: Account.legacyId,
      );
      final container = makeContainer();
      await container.read(connectionControllerProvider.future);

      await container.read(connectionControllerProvider.notifier).disconnect();

      final signOutRequest = instance.requests.singleWhere(isSignOutRequest);
      expect(signOutRequest.headers['x-api-key'], FakeInstance.validKey);
      expect(instance.keys.containsKey(FakeInstance.validKey), isFalse);
    });

    test(
      'revokes the active API Key via DELETE /api/auth/token before clearing '
      'local state',
      () async {
        store.stored = credentials;
        history.records['archive-1'] = '{}';
        await UploadQueueStore(preferences).write(const [
          PersistedUploadItem(
            id: 'u1',
            fileName: 'Letter.pdf',
            kind: PersistedUploadKind.processing,
            createdAtMs: 1000,
            documentId: 1000,
          ),
        ]);

        var localStateIntactDuringSignOut = false;
        instance.failRequest = (request) {
          if (isSignOutRequest(request)) {
            localStateIntactDuringSignOut =
                store.stored != null &&
                cache.clears == 0 &&
                share.clears == 0 &&
                history.records.isNotEmpty &&
                preferences.values.containsKey('upload_queue');
          }
          return null;
        };

        final container = makeContainer();
        await container.read(connectionControllerProvider.future);

        await container
            .read(connectionControllerProvider.notifier)
            .disconnect();

        expect(localStateIntactDuringSignOut, isTrue);
        final signOutRequest = instance.requests.singleWhere(isSignOutRequest);
        expect(signOutRequest.headers['x-api-key'], FakeInstance.validKey);
        expect(instance.keys.containsKey(FakeInstance.validKey), isFalse);
        expect(store.stored, isNull);
        expect(cache.clears, 1);
        expect(share.clears, 1);
        expect(history.records, isEmpty);
        expect(await UploadQueueStore(preferences).read(), isEmpty);
        expect(await UploadLibraryStore(preferences).read(), isNull);
        expect(uploadStaging.clears, 1);
        expect(
          container.read(connectionControllerProvider).value,
          isA<Disconnected>(),
        );
      },
    );

    final signOutFailures = <String, void Function(FakeInstance)>{
      'network unreachable': (f) =>
          f.networkFailure = FakeNetworkFailure.unreachable,
      'timeout': (f) => f.networkFailure = FakeNetworkFailure.timeout,
      '401 already revoked': (f) => f.keys.clear(),
      '404 not found': (f) =>
          f.failRequest = (r) => isSignOutRequest(r) ? 404 : null,
      '500 internal error': (f) => f.serverErrorStatus = 500,
    };

    signOutFailures.forEach((name, configure) {
      test(
        'still clears all local state when DELETE /api/auth/token fails with '
        '$name',
        () async {
          store.stored = credentials;
          history.records['archive-1'] = '{}';
          await UploadQueueStore(preferences).write(const [
            PersistedUploadItem(
              id: 'u1',
              fileName: 'Letter.pdf',
              kind: PersistedUploadKind.processing,
              createdAtMs: 1000,
              documentId: 1000,
            ),
          ]);
          configure(instance);
          final container = makeContainer();
          await container.read(connectionControllerProvider.future);

          await container
              .read(connectionControllerProvider.notifier)
              .disconnect();

          expect(instance.requests.any(isSignOutRequest), isTrue);
          expect(store.stored, isNull);
          expect(cache.clears, 1);
          expect(share.clears, 1);
          expect(history.records, isEmpty);
          expect(await UploadQueueStore(preferences).read(), isEmpty);
          expect(await UploadLibraryStore(preferences).read(), isNull);
          expect(uploadStaging.clears, 1);
          expect(
            container.read(connectionControllerProvider).value,
            isA<Disconnected>(),
          );
          expect(container.read(instanceClientProvider), isNull);
        },
      );
    });
  });

  test('credentials never print the API Key', () {
    expect(credentials.toString(), isNot(contains(FakeInstance.validKey)));
  });

  test('connecting and failing never logs the API Key', () async {
    final logs = <String>[];
    final originalDebugPrint = debugPrint;
    debugPrint = (message, {wrapWidth}) => logs.add('$message');
    addTearDown(() => debugPrint = originalDebugPrint);

    await runZoned(
      () async {
        for (final configure in <void Function()>[
          () {},
          () => instance.keys[FakeInstance.validKey] = const FakeApiKey(
            scopes: {'chat'},
          ),
          () => instance.networkFailure = FakeNetworkFailure.certificate,
          () => instance.keys[FakeInstance.validKey] = const FakeApiKey(
            rateLimited: true,
          ),
        ]) {
          instance = FakeInstance();
          store = FakeCredentialStore();
          configure();
          final container = makeContainer();
          await container.read(connectionControllerProvider.future);
          try {
            await container
                .read(connectionControllerProvider.notifier)
                .connect(credentials);
          } on InstanceError catch (e) {
            logs.add('$e');
          }
          logs.add('${container.read(connectionControllerProvider)}');
        }
      },
      zoneSpecification: ZoneSpecification(
        print: (self, parent, zone, line) => logs.add(line),
      ),
    );

    expect(logs, isNotEmpty);
    expect(logs.join('\n'), isNot(contains(FakeInstance.validKey)));
  });

  group('signIn', () {
    test(
      'sends resolved deviceName, verifies session and read access, and stores '
      'only URL and issued API Key',
      () async {
        final container = testContainer(
          instance: instance,
          store: store,
          deviceName: 'iPhone 15',
        );
        await container.read(connectionControllerProvider.future);

        final result = await signInWithPassword(
          container,
          settings: ConnectionSettings(credentials.url),
          username: FakeInstance.validUsername,
          password: FakeInstance.validPassword,
        );

        expect(result, isA<SignedIn>());
        final issuedKey = (result as SignedIn).credentials.apiKey;
        expect(store.stored?.url, credentials.url);
        expect(store.stored?.apiKey, issuedKey);
        expect(store.stored?.apiKey, isNot(FakeInstance.validPassword));
        expect(
          container.read(connectionControllerProvider).value,
          isA<Connected>(),
        );

        final tokenRequest = instance.requests.firstWhere(
          (r) => r.uri.path == '/api/auth/token',
        );
        expect(tokenRequest.data, {
          'username': FakeInstance.validUsername,
          'password': FakeInstance.validPassword,
          'deviceName': 'iPhone 15',
        });
        expect(
          instance.requests.any(
            (r) =>
                r.uri.path == '/api/documents' &&
                r.headers['x-api-key'] == issuedKey,
          ),
          isTrue,
        );
      },
    );

    test('fails with InvalidCredentialsError and stores nothing', () async {
      final container = makeContainer();
      await container.read(connectionControllerProvider.future);

      await expectLater(
        signInWithPassword(
          container,
          settings: ConnectionSettings(credentials.url),
          username: FakeInstance.validUsername,
          password: 'wrong-password',
        ),
        throwsA(isA<InvalidCredentialsError>()),
      );

      expect(store.stored, isNull);
      expect(
        container.read(connectionControllerProvider).value,
        isA<Disconnected>(),
      );
    });

    test('fails with PasswordSignInDisabledError and stores nothing', () async {
      instance.passwordLoginEnabled = false;
      final container = makeContainer();
      await container.read(connectionControllerProvider.future);

      await expectLater(
        signInWithPassword(
          container,
          settings: ConnectionSettings(credentials.url),
          username: FakeInstance.validUsername,
          password: FakeInstance.validPassword,
        ),
        throwsA(isA<PasswordSignInDisabledError>()),
      );

      expect(store.stored, isNull);
    });

    test(
      'fails with MissingScopeError if issued API Key lacks read access, '
      'revokes the issued key via DELETE /api/auth/token, and stores nothing',
      () async {
        instance.issuedKeyScopes = const {'chat'};
        final container = makeContainer();
        await container.read(connectionControllerProvider.future);

        await expectLater(
          signInWithPassword(
            container,
            settings: ConnectionSettings(credentials.url),
            username: FakeInstance.validUsername,
            password: FakeInstance.validPassword,
          ),
          throwsA(
            isA<MissingScopeError>().having(
              (e) => e.scope,
              'scope',
              ApiKeyScope.read,
            ),
          ),
        );

        expectIssuedKeyRevoked();
      },
    );

    test(
      'signIn still rethrows the original verification error when best-effort '
      'DELETE /api/auth/token fails',
      () async {
        instance.issuedKeyScopes = const {'chat'};
        instance.failRequest = (r) => isSignOutRequest(r) ? 500 : null;
        final container = makeContainer();
        await container.read(connectionControllerProvider.future);

        await expectLater(
          signInWithPassword(
            container,
            settings: ConnectionSettings(credentials.url),
            username: FakeInstance.validUsername,
            password: FakeInstance.validPassword,
          ),
          throwsA(
            isA<MissingScopeError>().having(
              (e) => e.scope,
              'scope',
              ApiKeyScope.read,
            ),
          ),
        );

        expect(instance.requests.any(isSignOutRequest), isTrue);
        expect(store.stored, isNull);
      },
    );

    test(
      'returns TwoFactorRequired without connecting or storing anything',
      () async {
        instance.twoFactorRequired = true;
        final container = makeContainer();
        await container.read(connectionControllerProvider.future);

        final result = await signInWithPassword(
          container,
          settings: ConnectionSettings(credentials.url),
          username: FakeInstance.validUsername,
          password: FakeInstance.validPassword,
        );

        expect(result, isA<TwoFactorRequired>());
        expect(store.stored, isNull);
        expect(store.writes, 0);
        expect(
          container.read(connectionControllerProvider).value,
          isA<Disconnected>(),
        );
      },
    );

    test('verifyTwoFactor exchanges ticket and code, checks read access, and stores '
        'only URL and issued API Key', () async {
      instance.twoFactorRequired = true;
      final container = makeContainer();
      await container.read(connectionControllerProvider.future);

      final challenge = await signInWithPassword(
        container,
        settings: ConnectionSettings(credentials.url),
        username: FakeInstance.validUsername,
        password: FakeInstance.validPassword,
      ) as TwoFactorRequired;

      await verifyTwoFactorCode(
        container,
        settings: ConnectionSettings(credentials.url),
        challenge: challenge.challenge,
        code: FakeInstance.validTwoFactorCode,
      );

      expect(store.stored, isNotNull);
      expect(store.stored!.url, credentials.url);
      expect(store.stored!.apiKey, isNotEmpty);
      expect(
        store.stored!.apiKey,
        isNot((challenge.challenge as TicketChallenge).ticket),
      );
      expect(store.stored!.apiKey, isNot(FakeInstance.validTwoFactorCode));
      expect(store.stored!.apiKey, isNot(FakeInstance.validPassword));
      expect(
        container.read(connectionControllerProvider).value,
        isA<Connected>(),
      );
      expect(
        instance.requests.any(
          (r) =>
              r.uri.path == '/api/documents' &&
              r.headers['x-api-key'] == store.stored!.apiKey,
        ),
        isTrue,
      );
    });

    test(
      'verifyTwoFactor fails on invalid code without storing credentials',
      () async {
        instance.twoFactorRequired = true;
        final container = makeContainer();
        await container.read(connectionControllerProvider.future);

        final challenge = await signInWithPassword(
          container,
          settings: ConnectionSettings(credentials.url),
          username: FakeInstance.validUsername,
          password: FakeInstance.validPassword,
        ) as TwoFactorRequired;

        await expectLater(
          verifyTwoFactorCode(
            container,
            settings: ConnectionSettings(credentials.url),
            challenge: challenge.challenge,
            code: '000000',
          ),
          throwsA(isA<InvalidTwoFactorCodeError>()),
        );

        expect(store.stored, isNull);
        expect(
          container.read(connectionControllerProvider).value,
          isA<Disconnected>(),
        );
      },
    );

    test(
      'verifyTwoFactor revokes the issued API Key via DELETE /api/auth/token '
      'when read access check fails and stores nothing',
      () async {
        instance.twoFactorRequired = true;
        instance.issuedKeyScopes = const {'chat'};
        final container = makeContainer();
        await container.read(connectionControllerProvider.future);

        final challenge = await signInWithPassword(
          container,
          settings: ConnectionSettings(credentials.url),
          username: FakeInstance.validUsername,
          password: FakeInstance.validPassword,
        ) as TwoFactorRequired;

        await expectLater(
          verifyTwoFactorCode(
            container,
            settings: ConnectionSettings(credentials.url),
            challenge: challenge.challenge,
            code: FakeInstance.validTwoFactorCode,
          ),
          throwsA(
            isA<MissingScopeError>().having(
              (e) => e.scope,
              'scope',
              ApiKeyScope.read,
            ),
          ),
        );

        expectIssuedKeyRevoked();
        expect(
          container.read(connectionControllerProvider).value,
          isA<Disconnected>(),
        );
      },
    );
  });

  group('transient InstanceClient error logging', () {
    test('checkInstance logs network errors to AppLogger', () async {
      instance.networkFailure = FakeNetworkFailure.timeout;
      final container = makeContainer();
      await container.read(connectionControllerProvider.future);

      await expectLater(
        container
            .read(connectionControllerProvider.notifier)
            .checkInstance(ConnectionSettings(credentials.url)),
        throwsA(isA<TimeoutError>()),
      );

      expect(logs.entries, hasLength(1));
      final entry = logs.entries.single;
      expect(entry.level, AppLogLevel.error);
      expect(entry.tag, 'instance');
      expect(entry.message, 'GET /api/session failed (TimeoutError)');
    });

    test('signIn logs auth failures to AppLogger without password', () async {
      final container = makeContainer();
      await container.read(connectionControllerProvider.future);

      await expectLater(
        signInWithPassword(
          container,
          settings: ConnectionSettings(credentials.url),
          username: FakeInstance.validUsername,
          password: 'wrong-password',
        ),
        throwsA(isA<InvalidCredentialsError>()),
      );

      expect(logs.entries, hasLength(1));
      final entry = logs.entries.single;
      expect(entry.level, AppLogLevel.warning);
      expect(entry.tag, 'instance');
      expect(entry.message, 'POST /api/auth/token failed (UnauthorizedError)');
      expect(entry.message, isNot(contains('wrong-password')));
    });

    test(
      'connect logs connection failures to AppLogger without API Key',
      () async {
        instance.serverErrorStatus = 503;
        final container = makeContainer();
        await container.read(connectionControllerProvider.future);

        await expectLater(
          container
              .read(connectionControllerProvider.notifier)
              .connect(pastedCredentials),
          throwsA(isA<InternalError>()),
        );

        expect(logs.entries, hasLength(1));
        final entry = logs.entries.single;
        expect(entry.level, AppLogLevel.error);
        expect(entry.tag, 'instance');
        expect(entry.message, 'GET /api/session failed (InternalError)');
        expect(entry.message, isNot(contains(FakeInstance.validKey)));
      },
    );
  });

  group('Paperless-ngx', () {
    final ngxCredentials = Credentials(
      url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
      apiKey: FakeNgxInstance.validToken,
      instanceType: InstanceType.paperlessNgx,
    );

    test('checkInstance tells a Paperless-ngx Instance by its token '
        'endpoint', () async {
      final ngx = FakeNgxInstance();
      final container = testContainer(httpAdapter: ngx, store: store);
      await container.read(connectionControllerProvider.future);

      final type = await container
          .read(connectionControllerProvider.notifier)
          .checkInstance(
            ConnectionSettings(InstanceUrl.parse(FakeNgxInstance.baseUrl)),
          );

      expect(type, InstanceType.paperlessNgx);
      expect(
        ngx.requests.map((r) => r.uri.path),
        containsAllInOrder(['/api/session', '/api/token/']),
      );
    });

    test('connect reads the user and keeps the Account without a '
        'session', () async {
      final ngx = FakeNgxInstance();
      final container = testContainer(httpAdapter: ngx, store: store);
      await container.read(connectionControllerProvider.future);

      await container
          .read(connectionControllerProvider.notifier)
          .connect(ngxCredentials);

      final status =
          container.read(connectionControllerProvider).value! as Connected;
      expect(status.credentials.instanceType, InstanceType.paperlessNgx);
      expect(status.account.username, FakeNgxInstance.validUsername);
      expect(status.account.displayName, 'Casey Jones');
      expect(status.session, isNull);
      expect(store.stored, ngxCredentials);
    });

    test('connect refuses an API Token the Instance does not accept', () async {
      final ngx = FakeNgxInstance();
      final container = testContainer(httpAdapter: ngx, store: store);
      await container.read(connectionControllerProvider.future);

      await expectLater(
        container
            .read(connectionControllerProvider.notifier)
            .connect(
              Credentials(
                url: ngxCredentials.url,
                apiKey: 'nope',
                instanceType: InstanceType.paperlessNgx,
              ),
            ),
        throwsA(isA<UnauthorizedError>()),
      );
      expect(store.stored, isNull);
    });

    test('the API Token of a sign-in is not revoked when the check after it '
        'fails', () async {
      final ngx = FakeNgxInstance()
        ..failRequest = (r) => r.uri.path == '/api/ui_settings/' ? 500 : null;
      final container = testContainer(httpAdapter: ngx, store: store);
      await container.read(connectionControllerProvider.future);

      await expectLater(
        signInWithPassword(
          container,
          type: InstanceType.paperlessNgx,
          settings: ngxCredentials.connectionSettings,
          username: FakeNgxInstance.validUsername,
          password: FakeNgxInstance.validPassword,
        ),
        throwsA(isA<InternalError>()),
      );

      expect(ngx.requests.where((r) => r.method == 'DELETE'), isEmpty);
      expect(store.stored, isNull);
    });

    test('signing in again as the same user does not revoke the replaced API '
        'Token', () async {
      final ngx = FakeNgxInstance();
      store.accounts = AccountList(
        accounts: [
          Account(
            id: 'n1',
            username: FakeNgxInstance.validUsername,
            credentials: Credentials.at(
              ngxCredentials.connectionSettings,
              apiKey: 'an-earlier-token',
              instanceType: InstanceType.paperlessNgx,
            ),
          ),
        ],
        activeId: 'n1',
      );
      final container = testContainer(httpAdapter: ngx, store: store);
      await container.read(connectionControllerProvider.future);

      await signInWithPassword(
        container,
        type: InstanceType.paperlessNgx,
        settings: ngxCredentials.connectionSettings,
        username: FakeNgxInstance.validUsername,
        password: FakeNgxInstance.validPassword,
      );

      expect(store.accounts.accounts.single.id, 'n1');
      expect(store.stored!.apiKey, FakeNgxInstance.validToken);
      expect(ngx.requests.where((r) => r.method == 'DELETE'), isEmpty);
    });

    test('disconnect signs out on the device only: Paperless-ngx has no '
        'endpoint to revoke an API Token', () async {
      final ngx = FakeNgxInstance();
      store.stored = ngxCredentials;
      final container = testContainer(
        httpAdapter: ngx,
        store: store,
        cache: cache,
        share: share,
        history: history,
      );
      await container.read(connectionControllerProvider.future);

      await container.read(connectionControllerProvider.notifier).disconnect();

      expect(ngx.requests, isEmpty);
      expect(store.stored, isNull);
      expect(cache.clears, 1);
      expect(share.clears, 1);
    });
  });
}
