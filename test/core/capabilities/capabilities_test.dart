import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/cache/app_cache.dart';
import 'package:paperless_ai/core/chat_history/chat_history_store.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/session_info.dart';
import 'package:paperless_ai/core/install/install_marker.dart';
import 'package:paperless_ai/core/upload/pending_upload_store.dart';

import '../../support/fake_chat_history_store.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_install_marker.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_pending_upload_store.dart';

void main() {
  late FakeInstance instance;
  late FakeCredentialStore store;

  final credentials = Credentials(
    url: InstanceUrl.parse(FakeInstance.baseUrl),
    apiKey: FakeInstance.validKey,
  );

  ProviderContainer makeContainer() {
    final container = ProviderContainer(
      overrides: [
        instanceHttpAdapterProvider.overrideWithValue(instance),
        credentialStoreProvider.overrideWithValue(store),
        appCacheProvider.overrideWithValue(FakeAppCache()),
        installMarkerProvider.overrideWithValue(FakeInstallMarker()),
        chatHistoryStoreProvider.overrideWithValue(FakeChatHistoryStore()),
        pendingUploadStoreProvider.overrideWithValue(FakePendingUploadStore()),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  /// Starts the app with stored credentials and waits for the Capabilities.
  Future<Capabilities?> capabilitiesOnStart(ProviderContainer c) async {
    final sub = c.listen(capabilitiesProvider, (_, _) {});
    addTearDown(sub.close);
    return c.read(capabilitiesProvider.future);
  }

  void useKey(FakeApiKey key) => instance.keys[FakeInstance.validKey] = key;

  setUp(() {
    instance = FakeInstance();
    store = FakeCredentialStore(credentials);
  });

  test('Built-in Archive with a full key allows everything', () async {
    final caps = await capabilitiesOnStart(makeContainer());

    expect(caps!.archiveMode, ArchiveMode.builtIn);
    expect(caps.canRead, isTrue);
    expect(caps.archiveChat, Access.available);
    expect(caps.upload, Access.available);
    expect(caps.hasLibraries, isTrue);
    expect(caps.libraries.map((l) => l.name), ['Household', 'Family']);
  });

  test('Companion Mode has no Libraries and explains disabled chat', () async {
    instance
      ..archiveMode = FakeArchiveMode.paperless
      ..ragEnabled = false;

    final caps = await capabilitiesOnStart(makeContainer());

    expect(caps!.archiveMode, ArchiveMode.companion);
    expect(caps.archiveChat, Access.disabledOnInstance);
    expect(caps.documentChat, Access.available);
    expect(caps.upload, Access.available);
    expect(caps.hasLibraries, isFalse);
    expect(caps.libraries, isEmpty);
  });

  for (final mode in FakeArchiveMode.values) {
    test(
      'a read-only key in ${mode.name} may neither chat nor upload',
      () async {
        instance.archiveMode = mode;
        useKey(const FakeApiKey(scopes: {'read'}));

        final caps = await capabilitiesOnStart(makeContainer());

        expect(caps!.canRead, isTrue);
        expect(caps.archiveChat, Access.missingPermission);
        expect(caps.documentChat, Access.missingPermission);
        expect(caps.upload, Access.missingPermission);
      },
    );
  }

  test('a key with chat but no upload scope may chat only', () async {
    useKey(const FakeApiKey(scopes: {'read', 'chat'}));

    final caps = await capabilitiesOnStart(makeContainer());

    expect(caps!.archiveChat, Access.available);
    expect(caps.upload, Access.missingPermission);
  });

  test('upload in the Built-in Archive needs a Library to write to', () async {
    instance.libraries = const [
      FakeLibrary(id: 3, name: 'Family', role: 'viewer'),
    ];

    final caps = await capabilitiesOnStart(makeContainer());

    expect(caps!.upload, Access.noWritableLibrary);
    expect(caps.libraries.single.role, LibraryRole.viewer);
  });

  int sessionChecks() =>
      instance.requests.where((r) => r.uri.path == '/api/session').length;

  test('nothing is detected while disconnected', () async {
    store.stored = null;

    expect(await capabilitiesOnStart(makeContainer()), isNull);
    expect(instance.requests, isEmpty);
  });

  test('connecting detects the Capabilities of the new key', () async {
    store.stored = null;
    useKey(const FakeApiKey(scopes: {'read', 'upload'}));
    final container = makeContainer();
    await capabilitiesOnStart(container);

    await container
        .read(connectionControllerProvider.notifier)
        .connect(credentials);
    final caps = await container.read(capabilitiesProvider.future);

    expect(caps!.upload, Access.available);
    expect(caps.archiveChat, Access.missingPermission);
  });

  test('a missing permission during use re-checks the Capabilities', () async {
    final container = makeContainer();
    expect(
      (await capabilitiesOnStart(container))!.archiveChat,
      Access.available,
    );

    // The chat permission is taken away on the Instance.
    useKey(const FakeApiKey(scopes: {'read', 'upload'}));
    await expectLater(
      container.read(instanceClientProvider)!.postJson('/api/rag/search', {
        'query': 'invoices',
      }),
      throwsA(isA<MissingScopeError>()),
    );
    await pumpEventQueue();

    final caps = await container.read(capabilitiesProvider.future);
    expect(caps!.archiveChat, Access.missingPermission);
  });

  test('a forbidden answer during use re-checks the Capabilities', () async {
    final container = makeContainer();
    await capabilitiesOnStart(container);
    expect(sessionChecks(), 1);

    await expectLater(
      container.read(instanceClientProvider)!.getJson('/api/api-keys'),
      throwsA(isA<ForbiddenError>()),
    );
    await pumpEventQueue();
    await container.read(capabilitiesProvider.future);

    expect(sessionChecks(), 2);
  });

  test('detection itself does not loop on missing permissions', () async {
    useKey(const FakeApiKey(scopes: {'read'}));
    final container = makeContainer();

    await capabilitiesOnStart(container);
    await pumpEventQueue();
    await container.read(capabilitiesProvider.future);

    expect(sessionChecks(), 1);
  });

  test('a revoked key is reported on start', () async {
    instance.keys.clear();

    await expectLater(
      capabilitiesOnStart(makeContainer()),
      throwsA(isA<UnauthorizedError>()),
    );
  });
}
