import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/session_info.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_container.dart';

void main() {
  late FakeInstance instance;
  late FakeCredentialStore store;

  final credentials = Credentials(
    url: InstanceUrl.parse(FakeInstance.baseUrl),
    apiKey: FakeInstance.validKey,
  );

  ProviderContainer makeContainer() =>
      testContainer(instance: instance, store: store);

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

  test('the Processing Status of an upload can be followed only in the '
      'Built-in Archive with read access', () async {
    final builtIn = await capabilitiesOnStart(makeContainer());
    expect(builtIn!.canTrackProcessing, isTrue);
  });

  test('Companion Mode returns no Document to follow', () async {
    instance.archiveMode = FakeArchiveMode.paperless;

    final caps = await capabilitiesOnStart(makeContainer());

    expect(caps!.canTrackProcessing, isFalse);
  });

  test(
    'a key without the read scope cannot follow Processing Status',
    () async {
      useKey(const FakeApiKey(scopes: {'upload'}));

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.canTrackProcessing, isFalse);
    },
  );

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

  test('remembering the user the Instance reported detects nothing '
      'again', () async {
    final container = makeContainer();

    await capabilitiesOnStart(container);
    await pumpEventQueue();

    final status =
        container.read(connectionControllerProvider).value! as Connected;
    expect(status.account.username, 'anna');
    expect(sessionChecks(), 1);
    expect(container.read(capabilitiesProvider).isLoading, isFalse);
  });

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

  group('trash Capabilities', () {
    test('Built-in Archive with full key allows trash, restore and purge '
        'by Library role', () async {
      instance.libraries = const [
        FakeLibrary(id: 1, name: 'Owned', role: 'owner'),
        FakeLibrary(id: 2, name: 'Edited', role: 'editor'),
        FakeLibrary(id: 3, name: 'Viewed', role: 'viewer'),
      ];

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.trash, Access.available);
      expect(caps.canRestoreDocument(libraryId: 1), isTrue);
      expect(caps.canRestoreDocument(libraryId: 2), isTrue);
      expect(caps.canRestoreDocument(libraryId: 3), isFalse);
      expect(caps.canPurgeDocument(libraryId: 1), isTrue);
      expect(caps.canPurgeDocument(libraryId: 2), isFalse);
      expect(caps.canPurgeDocument(libraryId: 3), isFalse);
    });

    test('Companion Mode disables trash', () async {
      instance.archiveMode = FakeArchiveMode.paperless;

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.trash, Access.disabledOnInstance);
      expect(caps.canRestoreDocument(), isFalse);
      expect(caps.canPurgeDocument(), isFalse);
    });

    test(
      'read-only key can view trash but neither restore nor purge',
      () async {
        useKey(const FakeApiKey(scopes: {'read'}));

        final caps = await capabilitiesOnStart(makeContainer());

        expect(caps!.trash, Access.available);
        expect(caps.canRestoreDocument(libraryId: 1), isFalse);
        expect(caps.canPurgeDocument(libraryId: 1), isFalse);
      },
    );

    test('key without read scope lacks permission for trash', () async {
      useKey(const FakeApiKey(scopes: {'write', 'delete'}));

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.trash, Access.missingPermission);
      expect(caps.canRestoreDocument(libraryId: 1), isFalse);
      expect(caps.canPurgeDocument(libraryId: 1), isFalse);
    });

    test('admin with null Library role may restore and purge', () async {
      useKey(const FakeApiKey(scopes: FakeApiKey.allScopes, role: 'admin'));
      instance.libraries = const [
        FakeLibrary(id: 1, name: 'Archive', role: null),
      ];

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.canRestoreDocument(libraryId: 1), isTrue);
      expect(caps.canPurgeDocument(libraryId: 1), isTrue);
    });
  });

  group('metadata management', () {
    test('Built-in Archive with full key gates metadata writes by Library '
        'role', () async {
      instance.libraries = const [
        FakeLibrary(id: 1, name: 'Owned', role: 'owner'),
        FakeLibrary(id: 2, name: 'Edited', role: 'editor'),
        FakeLibrary(id: 3, name: 'Viewed', role: 'viewer'),
      ];

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.canManageMetadata, isTrue);
      expect(caps.canManageMetadataItem(), isTrue);
      expect(caps.canManageMetadataItem(libraryId: 1), isTrue);
      expect(caps.canManageMetadataItem(libraryId: 2), isTrue);
      expect(caps.canManageMetadataItem(libraryId: 3), isFalse);
    });

    test(
      'Companion Mode with metadata scope allows managing metadata',
      () async {
        instance.archiveMode = FakeArchiveMode.paperless;

        final caps = await capabilitiesOnStart(makeContainer());

        expect(caps!.canManageMetadata, isTrue);
        expect(caps.canManageMetadataItem(), isTrue);
      },
    );

    test('read-only key cannot manage metadata', () async {
      useKey(const FakeApiKey(scopes: {'read'}));

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.canRead, isTrue);
      expect(caps.canManageMetadata, isFalse);
      expect(caps.canManageMetadataItem(libraryId: 1), isFalse);
    });

    test(
      'Built-in Archive with only viewer Libraries cannot create metadata',
      () async {
        instance.libraries = const [
          FakeLibrary(id: 3, name: 'Viewed', role: 'viewer'),
        ];

        final caps = await capabilitiesOnStart(makeContainer());

        expect(caps!.canManageMetadata, isTrue);
        expect(caps.canManageMetadataItem(), isFalse);
        expect(caps.canManageMetadataItem(libraryId: 3), isFalse);
      },
    );

    test(
      'disables metadata writes when archive reports manageMetadata false',
      () async {
        instance.manageMetadata = false;

        final caps = await capabilitiesOnStart(makeContainer());

        expect(caps!.canManageMetadata, isFalse);
        expect(caps.canManageMetadataItem(libraryId: 1), isFalse);
      },
    );
  });

  group('bulk ZIP download capability', () {
    test('is available on Paperless-AI 4.8.1+ with read scope', () async {
      instance.version = '4.8.1';
      useKey(const FakeApiKey(scopes: {'read'}));

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.canDownloadZip, isTrue);
    });

    test('is available in Companion Mode on 4.8.1+ with read scope', () async {
      instance
        ..version = '4.9.0-beta.1'
        ..archiveMode = FakeArchiveMode.paperless;
      useKey(const FakeApiKey(scopes: {'read'}));

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.canDownloadZip, isTrue);
    });

    test('is unavailable on Paperless-AI older than 4.8.1', () async {
      instance.version = '4.8.0';

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.canDownloadZip, isFalse);
    });

    test('is unavailable without read scope even on 4.8.1+', () async {
      instance.version = '4.8.1';
      useKey(const FakeApiKey(scopes: {'upload'}));

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.canDownloadZip, isFalse);
    });
  });
  group('Share Links', () {
    setUp(() => instance.shareLinks = true);

    test('Built-in Archive with share links allows them in writable '
        'Libraries only', () async {
      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.canShareLinks(libraryId: 1), isTrue); // editor
      expect(caps.canShareLinks(libraryId: 3), isFalse); // viewer
    });

    test('an owner and an admin may share', () async {
      instance.libraries = const [
        FakeLibrary(id: 1, name: 'Household', role: 'owner'),
        FakeLibrary(id: 3, name: 'Family'),
      ];
      final caps = await capabilitiesOnStart(makeContainer());
      expect(caps!.canShareLinks(libraryId: 1), isTrue);
      expect(caps.canShareLinks(libraryId: 3), isFalse);

      useKey(const FakeApiKey(role: 'admin'));
      final admin = await capabilitiesOnStart(makeContainer());
      expect(admin!.canShareLinks(libraryId: 3), isTrue);
    });

    test(
      'hidden when the Instance does not report share links (4.8.0)',
      () async {
        instance.shareLinks = null;

        final caps = await capabilitiesOnStart(makeContainer());

        expect(caps!.canShareLinks(libraryId: 1), isFalse);
      },
    );

    test('hidden when share links are switched off on the Instance', () async {
      instance.shareLinks = false;

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.canShareLinks(libraryId: 1), isFalse);
    });

    test('hidden in Companion Mode', () async {
      instance.archiveMode = FakeArchiveMode.paperless;

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.canShareLinks(), isFalse);
    });

    for (final missing in ['read', 'write']) {
      test('hidden without the $missing scope', () async {
        useKey(
          FakeApiKey(
            scopes: {'read', 'write', 'upload', 'chat'}..remove(missing),
          ),
        );

        final caps = await capabilitiesOnStart(makeContainer());

        expect(caps!.canShareLinks(libraryId: 1), isFalse);
      });
    }
  });

  group('Share Links overview', () {
    setUp(() {
      instance
        ..shareLinks = true
        ..shareLinkList = true;
    });

    test('available in Built-in Archive with shareLinks, shareLinkList, '
        'read+write and a writable Library', () async {
      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.shareLinksOverview, isTrue);
    });

    test('hidden when shareLinkList is absent (Paperless-AI 4.8.x)', () async {
      instance.shareLinkList = null;

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.shareLinksOverview, isFalse);
    });

    test('hidden when shareLinkList is false', () async {
      instance.shareLinkList = false;

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.shareLinksOverview, isFalse);
    });

    test('hidden when shareLinks is false', () async {
      instance.shareLinks = false;

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.shareLinksOverview, isFalse);
    });

    test('hidden when the user has only viewer Libraries', () async {
      instance.libraries = const [
        FakeLibrary(id: 3, name: 'Family', role: 'viewer'),
      ];

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.shareLinksOverview, isFalse);
    });

    test('available when Built-in Archive has no Libraries', () async {
      instance
        ..builtinHasLibraries = false
        ..libraries = const [];

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.shareLinksOverview, isTrue);
    });

    test('hidden in Companion Mode', () async {
      instance.archiveMode = FakeArchiveMode.paperless;

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.shareLinksOverview, isFalse);
    });

    for (final missing in ['read', 'write']) {
      test('hidden without the $missing scope', () async {
        useKey(
          FakeApiKey(
            scopes: {'read', 'write', 'upload', 'chat'}..remove(missing),
          ),
        );

        final caps = await capabilitiesOnStart(makeContainer());

        expect(caps!.shareLinksOverview, isFalse);
      });
    }
  });

  group('editing Document metadata', () {
    test('needs write access to the Library of the Document', () async {
      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.canEditDocument(libraryId: 1), isTrue); // editor
      expect(caps.canEditDocument(libraryId: 3), isFalse); // viewer
    });

    test('Companion Mode allows it with the write scope', () async {
      instance.archiveMode = FakeArchiveMode.paperless;

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.canEditDocument(), isTrue);
    });

    test('hidden without the write scope', () async {
      useKey(const FakeApiKey(scopes: {'read', 'upload', 'chat'}));

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.canEditDocument(libraryId: 1), isFalse);
    });
  });

  group('Document Notes', () {
    setUp(() => instance.version = '4.8.1');

    test('Built-in Archive 4.8.1+ allows reading notes and gates adding by '
        'Library role', () async {
      instance.libraries = const [
        FakeLibrary(id: 1, name: 'Owned', role: 'owner'),
        FakeLibrary(id: 2, name: 'Edited', role: 'editor'),
        FakeLibrary(id: 3, name: 'Viewed', role: 'viewer'),
      ];

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.canReadNotes, isTrue);
      expect(caps.canAddNote(libraryId: 1), isTrue);
      expect(caps.canAddNote(libraryId: 2), isTrue);
      expect(caps.canAddNote(libraryId: 3), isFalse);
      expect(caps.canDeleteNote(noteCanDelete: true), isTrue);
      expect(caps.canDeleteNote(noteCanDelete: false), isFalse);
    });

    test('admin with null Library role may add notes', () async {
      useKey(const FakeApiKey(scopes: FakeApiKey.allScopes, role: 'admin'));
      instance.libraries = const [
        FakeLibrary(id: 1, name: 'Archive', role: null),
      ];

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.canReadNotes, isTrue);
      expect(caps.canAddNote(libraryId: 1), isTrue);
    });

    test('read-only key can read notes but neither add nor delete', () async {
      useKey(const FakeApiKey(scopes: {'read'}));

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.canReadNotes, isTrue);
      expect(caps.canAddNote(libraryId: 1), isFalse);
      expect(caps.canDeleteNote(noteCanDelete: true), isFalse);
    });

    test('hidden without the read scope', () async {
      useKey(const FakeApiKey(scopes: {'write'}));

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.canReadNotes, isFalse);
      expect(caps.canAddNote(libraryId: 1), isFalse);
      expect(caps.canDeleteNote(noteCanDelete: true), isFalse);
    });

    test('hidden on Paperless-AI older than 4.8.1', () async {
      instance.version = '4.8.0';

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.canReadNotes, isFalse);
      expect(caps.canAddNote(libraryId: 1), isFalse);
      expect(caps.canDeleteNote(noteCanDelete: true), isFalse);
    });

    test('hidden in Companion Mode even on 4.8.1+', () async {
      instance.archiveMode = FakeArchiveMode.paperless;

      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps!.canReadNotes, isFalse);
      expect(caps.canAddNote(), isFalse);
      expect(caps.canDeleteNote(noteCanDelete: true), isFalse);
    });
  });
}
