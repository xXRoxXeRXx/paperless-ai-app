import 'dart:ui' show Locale;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_connection.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/paperless_ngx_auth.dart';
import 'package:paperless_ai/core/instance/session_info.dart';
import 'package:paperless_ai/features/documents/data/paperless_ngx/paperless_ngx_share_links_repository.dart';
import 'package:paperless_ai/features/documents/data/paperless_ngx/paperless_ngx_document_notes_repository.dart';
import 'package:paperless_ai/features/calendar/data/calendar_repository.dart';
import 'package:paperless_ai/features/chat/data/chat_repository.dart';
import 'package:paperless_ai/features/chat/data/paperless_ngx/paperless_ngx_chat_repository.dart';
import 'package:paperless_ai/features/documents/data/document_notes_repository.dart';
import 'package:paperless_ai/features/documents/data/semantic_search_repository.dart';
import 'package:paperless_ai/features/documents/data/share_links_repository.dart';
import 'package:paperless_ai/core/shortcuts/app_shortcuts.dart';
import 'package:paperless_ai/features/documents/presentation/semantic_search_controller.dart';
import 'package:paperless_ai/features/shortcuts/presentation/app_shortcuts_scope.dart';
import 'package:paperless_ai/features/trash/data/paperless_ngx/paperless_ngx_trash_repository.dart';
import 'package:paperless_ai/features/trash/data/trash_repository.dart';

import '../../support/fake_app_log_store.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/test_container.dart';

FakeNgxUser _user({
  Set<String> permissions = const {},
  bool isSuperuser = false,
  String firstName = '',
  String lastName = '',
}) => FakeNgxUser(
  id: FakeNgxInstance.defaultUser.id,
  username: FakeNgxInstance.validUsername,
  password: FakeNgxInstance.validPassword,
  token: FakeNgxInstance.validToken,
  permissions: permissions,
  isSuperuser: isSuperuser,
  firstName: firstName,
  lastName: lastName,
);

void main() {
  late FakeNgxInstance ngx;

  final credentials = Credentials(
    url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
    apiKey: FakeNgxInstance.validToken,
    instanceType: InstanceType.paperlessNgx,
  );

  ProviderContainer makeContainer() =>
      testContainer(httpAdapter: ngx, store: FakeCredentialStore(credentials));

  Future<Capabilities> capabilitiesOnStart(ProviderContainer c) async {
    final sub = c.listen(capabilitiesProvider, (_, _) {});
    addTearDown(sub.close);
    final caps = await c.read(capabilitiesProvider.future);
    return caps!;
  }

  int profileReads() =>
      ngx.requests.where((r) => r.uri.path == '/api/ui_settings/').length;

  setUp(() => ngx = FakeNgxInstance());

  test(
    'are detected from ui_settings for the user behind the API Token',
    () async {
      final caps = await capabilitiesOnStart(makeContainer());

      expect(caps.instanceType, InstanceType.paperlessNgx);
      expect(caps.archiveMode, isNull);
      expect(caps.instanceVersion, '2.20.0');
      expect(caps.user!.username, FakeNgxInstance.validUsername);
      expect(caps.userName, 'Casey Jones');
      expect(caps.user!.role, UserRole.member);
      expect(caps.canRead, isTrue);
      expect(caps.upload, Access.available);
    },
  );

  final combinations = <String, (Set<String>, bool, Access)>{
    'view and add': (
      {ngxViewDocumentPermission, ngxAddDocumentPermission},
      true,
      Access.available,
    ),
    'view only': ({ngxViewDocumentPermission}, true, Access.missingPermission),
    'add only': ({ngxAddDocumentPermission}, false, Access.available),
    'neither': (<String>{}, false, Access.missingPermission),
  };
  combinations.forEach((name, spec) {
    final (permissions, canRead, upload) = spec;
    test('permissions: $name', () async {
      ngx.users[0] = _user(permissions: permissions);
      final caps = await capabilitiesOnStart(makeContainer());
      expect(caps.canRead, canRead);
      expect(caps.upload, upload);
    });
  });

  test('storage paths: in a bulk edit and several in the filter', () async {
    final caps = await capabilitiesOnStart(makeContainer());
    expect(caps.hasStoragePaths, isTrue);
    expect(caps.canBulkEditStoragePath, isTrue);
    expect(caps.filtersManyStoragePaths, isTrue);
    expect(caps.canClearCustomFields, isTrue);

    ngx.users[0] = _user(permissions: {ngxViewDocumentPermission});
    final readOnly = await capabilitiesOnStart(makeContainer());
    expect(readOnly.canBulkEditStoragePath, isFalse);
  });

  test('a member with add_document may upload (#264)', () async {
    ngx.users[0] = _user(permissions: {'view_document', 'add_document'});
    final caps = await capabilitiesOnStart(makeContainer());
    expect(caps.canRead, isTrue);
    expect(caps.upload, Access.available);
  });

  test('a superuser may read and add without listed permissions', () async {
    ngx.users[0] = _user(isSuperuser: true);
    final caps = Capabilities.deriveNgx(
      const PaperlessNgxProfile(
        user: SessionUser(username: 'admin', role: UserRole.admin),
        isSuperuser: true,
      ),
    );
    expect(caps.canRead, isTrue);
    expect(caps.upload, Access.available);

    final detected = await capabilitiesOnStart(makeContainer());
    expect(detected.user!.role, UserRole.admin);
    expect(detected.canRead, isTrue);
  });

  test(
    'every function Paperless-ngx does not offer yet is unsupported',
    () async {
      final caps = await capabilitiesOnStart(makeContainer());
      const unsupported = Access.unsupportedByInstanceType;

      expect(caps.calendar, unsupported);
      expect(caps.hasLibraries, isFalse);
      expect(caps.libraries, isEmpty);
    },
  );

  group('AI', () {
    Capabilities withAi(
      Set<String> permissions, {
      bool aiEnabled = true,
      bool isSuperuser = false,
    }) => Capabilities.deriveNgx(
      PaperlessNgxProfile(
        user: const SessionUser(username: 'casey'),
        permissions: permissions,
        isSuperuser: isSuperuser,
        aiEnabled: aiEnabled,
      ),
    );
    void expectAi(Capabilities caps, {required Access chat, Access? suggest}) {
      expect(caps.archiveChat, chat);
      expect(caps.documentChat, chat);
      expect(caps.aiSuggestions, suggest ?? chat);
    }

    const both = {ngxViewDocumentPermission, ngxChangeDocumentPermission};

    test('switched on: chat needs view_document, suggestions '
        'change_document', () {
      expectAi(withAi(both), chat: Access.available);
      expectAi(
        withAi({ngxViewDocumentPermission}),
        chat: Access.available,
        suggest: Access.missingPermission,
      );
      expectAi(
        withAi({ngxChangeDocumentPermission}),
        chat: Access.missingPermission,
        suggest: Access.available,
      );
      expectAi(withAi({}), chat: Access.missingPermission);
      expectAi(withAi({}, isSuperuser: true), chat: Access.available);
    });

    test('switched off: disabled, whatever the permissions', () {
      expectAi(withAi(both, aiEnabled: false), chat: Access.disabledOnInstance);
      expectAi(withAi({}, aiEnabled: false), chat: Access.disabledOnInstance);
    });

    for (final (settings, access) in [
      (<String, Object?>{'ai_enabled': true}, Access.available),
      (<String, Object?>{'ai_enabled': false}, Access.disabledOnInstance),
      (<String, Object?>{'ai_enabled': null}, Access.disabledOnInstance),
      (<String, Object?>{'ai_enabled': 'true'}, Access.disabledOnInstance),
      (<String, Object?>{}, Access.disabledOnInstance),
    ]) {
      test('ui_settings $settings: $access', () async {
        ngx.uiSettings = settings;
        ngx.users[0] = _user(permissions: both);
        expectAi(await capabilitiesOnStart(makeContainer()), chat: access);
        expect(profileReads(), 1);
      });
    }

    test('switched on, Archive Chat is a Shortcut, but there is no semantic '
        'search', () async {
      ngx.uiSettings = {'ai_enabled': true};
      final container = makeContainer();
      await capabilitiesOnStart(container);

      expect(container.read(semanticSearchAvailableProvider), isFalse);
      final sub = container.listen(
        launchWorkflowItemsProvider(const Locale('en')),
        (_, _) {},
      );
      addTearDown(sub.close);
      expect(
        sub.read().map((item) => item.shortcut),
        contains(AppShortcut.archiveChat),
      );
    });
  });

  group('editing and deleting', () {
    Capabilities withPermissions(Set<String> permissions) =>
        Capabilities.deriveNgx(
          PaperlessNgxProfile(
            user: const SessionUser(username: 'casey'),
            permissions: {ngxViewDocumentPermission, ...permissions},
          ),
        );

    test('follow change_document and delete_document', () {
      final both = withPermissions({
        ngxChangeDocumentPermission,
        ngxDeleteDocumentPermission,
      });
      expect(both.canWrite, isTrue);
      expect(both.canEditDocument(), isTrue);
      expect(both.canDelete, isTrue);
      expect(both.canDeleteDocument(userCanChange: null), isTrue);

      final none = withPermissions({});
      expect(none.canEditDocument(), isFalse);
      expect(none.canDeleteDocument(userCanChange: null), isFalse);

      // Paperless-ngx always moves a deleted Document to its Trash.
      expect(both.deleteMovesToTrash, isTrue);
      expect(none.deleteMovesToTrash, isTrue);

      final changeOnly = withPermissions({ngxChangeDocumentPermission});
      expect(changeOnly.canEditDocument(), isTrue);
      expect(changeOnly.canDeleteDocument(userCanChange: null), isFalse);
    });

    test('a Document the user may not change cannot be edited, even with '
        'the global permission', () {
      final caps = withPermissions({ngxChangeDocumentPermission});
      expect(caps.canEditDocument(userCanChange: true), isTrue);
      expect(caps.canEditDocument(userCanChange: false), isFalse);
      expect(caps.canEditDocument(userCanChange: null), isTrue);
    });

    test('a Document the user may not change cannot be deleted, even with '
        'the global permission', () {
      final caps = withPermissions({ngxDeleteDocumentPermission});
      expect(caps.canDeleteDocument(userCanChange: true), isTrue);
      expect(caps.canDeleteDocument(userCanChange: false), isFalse);
      expect(caps.canDeleteDocument(userCanChange: null), isTrue);
    });

    test('a superuser may edit and delete', () {
      final caps = Capabilities.deriveNgx(
        const PaperlessNgxProfile(
          user: SessionUser(username: 'admin'),
          isSuperuser: true,
        ),
      );
      expect(caps.canEditDocument(), isTrue);
      expect(caps.canDeleteDocument(userCanChange: null), isTrue);
    });

    test("bulk edits need the global permission and each Document's own", () {
      final caps = withPermissions({ngxChangeDocumentPermission});
      expect(caps.canBulkEdit, isTrue);
      expect(caps.canBulkEditDocument(userCanChange: true), isTrue);
      expect(caps.canBulkEditDocument(userCanChange: false), isFalse);
      expect(withPermissions({}).canBulkEdit, isFalse);
    });

    test('on Paperless-AI the Document permission is never given, which '
        'allows editing as before', () {
      const caps = Capabilities(
        archiveMode: ArchiveMode.builtIn,
        instanceVersion: '4.8.0',
        canRead: true,
        canWrite: true,
        archiveChat: Access.available,
        documentChat: Access.available,
        upload: Access.available,
        hasLibraries: false,
      );
      expect(caps.canEditDocument(), isTrue);
      expect(caps.canBulkEdit, isTrue);
      expect(caps.canBulkEditDocument(), isTrue);
    });
  });

  group('managing metadata', () {
    Capabilities withPermissions(Set<String> permissions) =>
        Capabilities.deriveNgx(
          PaperlessNgxProfile(
            user: const SessionUser(username: 'casey'),
            permissions: {ngxViewDocumentPermission, ...permissions},
          ),
        );

    test('follows add_, change_ and delete_ of each kind', () {
      final caps = withPermissions({
        'add_tag',
        'change_correspondent',
        'delete_documenttype',
      });
      expect(caps.canManageMetadata, isTrue);
      expect(caps.canAddMetadataItem(caps.tagRights), isTrue);
      expect(caps.canChangeMetadataItem(caps.tagRights), isFalse);
      expect(caps.canChangeMetadataItem(caps.correspondentRights), isTrue);
      expect(caps.canAddMetadataItem(caps.correspondentRights), isFalse);
      expect(caps.canDeleteMetadataItem(caps.documentTypeRights), isTrue);
      expect(caps.canDeleteMetadataItem(caps.tagRights), isFalse);
    });

    test('an item the user may not change can be neither renamed nor '
        'deleted', () {
      final caps = withPermissions({'change_tag', 'delete_tag'});
      expect(
        caps.canChangeMetadataItem(caps.tagRights, userCanChange: false),
        isFalse,
      );
      expect(
        caps.canDeleteMetadataItem(caps.tagRights, userCanChange: false),
        isFalse,
      );
      expect(
        caps.canDeleteMetadataItem(caps.tagRights, userCanChange: true),
        isTrue,
      );
    });

    test('the Trash lists only owned or unowned Documents', () {
      final caps = withPermissions({'delete_document'});
      expect(caps.trashListsOwnedOrUnownedOnly, isTrue);
    });

    test('every tag has a colour', () {
      final caps = withPermissions({'add_tag'});
      expect(caps.tagColorOptional, isFalse);
    });

    test('without any of them metadata cannot be managed', () {
      final caps = withPermissions({});
      expect(caps.canManageMetadata, isFalse);
      expect(caps.tagRights.any, isFalse);
    });

    test('on Paperless-AI every kind follows canManageMetadata', () {
      const on = Capabilities(
        archiveMode: ArchiveMode.builtIn,
        instanceVersion: '4.8.0',
        canRead: true,
        canManageMetadata: true,
        archiveChat: Access.available,
        documentChat: Access.available,
        upload: Access.available,
        hasLibraries: false,
      );
      expect(on.tagRights, same(MetadataRights.all));
      expect(on.canDeleteMetadataItem(on.documentTypeRights), isTrue);
      const off = Capabilities(
        archiveMode: ArchiveMode.builtIn,
        instanceVersion: '4.8.0',
        canRead: true,
        archiveChat: Access.available,
        documentChat: Access.available,
        upload: Access.available,
        hasLibraries: false,
      );
      expect(off.correspondentRights, same(MetadataRights.none));
    });
  });

  test('a Paperless-AI version gate never applies to Paperless-ngx', () {
    // 9.9.9 is past every Paperless-AI gate.
    final caps = Capabilities.deriveNgx(
      const PaperlessNgxProfile(
        user: SessionUser(username: 'casey'),
        permissions: {ngxViewDocumentPermission},
        version: '9.9.9',
      ),
    );
    expect(caps.canDownloadZip, isTrue);
  });

  group('Document Notes', () {
    Capabilities caps(
      Set<String> permissions, {
      String version = '2.20.0',
      bool notesEnabled = true,
    }) => Capabilities.deriveNgx(
      PaperlessNgxProfile(
        user: const SessionUser(username: 'casey'),
        permissions: permissions,
        version: version,
        notesEnabled: notesEnabled,
      ),
    );
    const all = {
      ngxViewDocumentPermission,
      ngxChangeDocumentPermission,
      ngxViewNotePermission,
      ngxAddNotePermission,
      ngxDeleteNotePermission,
    };

    test('follow the note permissions', () {
      final full = caps(all);
      expect(full.canReadNotes, isTrue);
      expect(full.canAddNote(), isTrue);
      expect(full.canDeleteNote(noteCanDelete: true), isTrue);

      final readOnly = caps({ngxViewDocumentPermission, ngxViewNotePermission});
      expect(readOnly.canReadNotes, isTrue);
      expect(readOnly.canAddNote(), isFalse);
      expect(readOnly.canDeleteNote(noteCanDelete: true), isFalse);

      expect(caps({ngxViewDocumentPermission}).canReadNotes, isFalse);
    });

    test('are off when the notes_enabled setting is off', () {
      final off = caps(all, notesEnabled: false);
      expect(off.canReadNotes, isFalse);
      expect(off.canAddNote(), isFalse);
      expect(off.canDeleteNote(noteCanDelete: true), isFalse);
    });

    test('adding and deleting need the Document\'s own permission', () {
      final full = caps(all);
      expect(full.canAddNote(userCanChange: false), isFalse);
      expect(
        full.canDeleteNote(noteCanDelete: true, userCanChange: false),
        isFalse,
      );
    });

    test('on 3.x they also need the Document permissions', () {
      const notesOnly = {
        ngxViewNotePermission,
        ngxAddNotePermission,
        ngxDeleteNotePermission,
      };
      final v2 = caps(notesOnly);
      expect(v2.canReadNotes, isTrue);
      expect(v2.canAddNote(), isTrue);

      final v3 = caps({
        ...notesOnly,
        ngxViewDocumentPermission,
      }, version: '3.0.0');
      expect(v3.canReadNotes, isTrue);
      expect(v3.canAddNote(), isFalse);
      expect(v3.canDeleteNote(noteCanDelete: true), isFalse);
      expect(caps(notesOnly, version: '3.0.0').canReadNotes, isFalse);
      expect(caps(all, version: '3.0.0').canAddNote(), isTrue);
    });
  });

  test('Share Links follow the share link permissions', () {
    Capabilities caps(Set<String> permissions) => Capabilities.deriveNgx(
      PaperlessNgxProfile(
        user: const SessionUser(username: 'casey'),
        permissions: {ngxViewDocumentPermission, ...permissions},
      ),
    );
    final full = caps({
      ngxViewShareLinkPermission,
      ngxAddShareLinkPermission,
      ngxDeleteShareLinkPermission,
    });
    expect(full.canShareLinks(), isTrue);
    expect(full.canShareLinks(userCanChange: false), isFalse);
    expect(full.canRevokeShareLinks, isTrue);
    expect(full.shareLinksOverview, isTrue);

    final viewOnly = caps({ngxViewShareLinkPermission});
    expect(viewOnly.canShareLinks(), isFalse);
    expect(viewOnly.canRevokeShareLinks, isFalse);
    expect(viewOnly.shareLinksOverview, isTrue);

    final none = caps({});
    expect(none.canShareLinks(), isFalse);
    expect(none.shareLinksOverview, isFalse);
  });

  test('following uploads needs the permission to view tasks', () {
    Capabilities caps(Set<String> permissions) => Capabilities.deriveNgx(
      PaperlessNgxProfile(
        user: const SessionUser(username: 'casey'),
        permissions: permissions,
      ),
    );
    expect(
      caps({ngxViewDocumentPermission, ngxViewTaskPermission})
          .canTrackProcessing,
      isTrue,
    );
    expect(caps({ngxViewDocumentPermission}).canTrackProcessing, isFalse);
    expect(caps({ngxViewTaskPermission}).canTrackProcessing, isFalse);
  });

  test('the trash needs the delete permission', () {
    Capabilities caps(Set<String> permissions) => Capabilities.deriveNgx(
      PaperlessNgxProfile(
        user: const SessionUser(username: 'casey'),
        permissions: permissions,
      ),
    );
    final deleter = caps({
      ngxViewDocumentPermission,
      ngxDeleteDocumentPermission,
    });
    expect(deleter.trash, Access.available);
    expect(deleter.canRestoreDocument(), isTrue);
    expect(deleter.canPurgeDocument(), isTrue);

    final editor = caps({
      ngxViewDocumentPermission,
      ngxChangeDocumentPermission,
    });
    expect(editor.trash, Access.missingPermission);
    expect(editor.canRestoreDocument(), isFalse);
    expect(editor.canPurgeDocument(), isFalse);
  });

  test('a ZIP download needs only the view permission, on any version', () {
    Capabilities caps(Set<String> permissions) => Capabilities.deriveNgx(
      PaperlessNgxProfile(
        user: const SessionUser(username: 'casey'),
        permissions: permissions,
        version: '2.16.0',
      ),
    );
    expect(caps({ngxViewDocumentPermission}).canDownloadZip, isTrue);
    expect(caps({}).canDownloadZip, isFalse);
  });

  test('a user with no permissions listed may do nothing', () {
    final caps = Capabilities.deriveNgx(
      const PaperlessNgxProfile(user: SessionUser(username: 'casey')),
    );
    expect(caps.canRead, isFalse);
    expect(caps.upload, Access.missingPermission);
  });

  test(
    'a forbidden answer during use detects the Capabilities again',
    () async {
      ngx.users[0] = _user(permissions: {ngxAddDocumentPermission});
      final container = makeContainer();
      final before = await capabilitiesOnStart(container);
      expect(before.canRead, isFalse);
      expect(profileReads(), 1);

      // The user was given the permission meanwhile.
      ngx.users[0] = _user(
        permissions: {ngxViewDocumentPermission, ngxAddDocumentPermission},
      );
      await expectLater(
        (container.read(instanceConnectionProvider)! as PaperlessNgxConnection)
            .client
            .getJson('/api/tags/'),
        throwsA(isA<ForbiddenError>()),
      );
      await pumpEventQueue();
      final after = await container.read(capabilitiesProvider.future);

      expect(profileReads(), 2);
      expect(after!.canRead, isTrue);
    },
  );

  test('a refused ui_settings fails detection once and is logged '
      '(#292)', () async {
    final logs = FakeAppLogStore();
    final container = testContainer(
      httpAdapter: ngx,
      store: FakeCredentialStore(credentials),
      logs: logs,
    );
    await capabilitiesOnStart(container);
    ngx.requests.clear();
    ngx.failRequest = (r) => r.uri.path == '/api/ui_settings/' ? 403 : null;

    await expectLater(
      container.read(capabilitiesProvider.notifier).recheck(),
      throwsA(isA<ForbiddenError>()),
    );
    // Long enough for a detection that restarts itself to do so.
    for (var i = 0; i < 10; i++) {
      await pumpEventQueue();
    }

    expect(profileReads(), 1);
    expect(container.read(capabilitiesProvider).detectionFailed, isTrue);
    expect((await logs.readAll()).map((e) => e.message), [
      'GET /api/ui_settings/ failed (ForbiddenError)',
    ]);
  });

  test('Calendar and the Paperless-AI-only repositories are null; Chat, '
      'Notes, Share Links and Trash have their own', () async {
    final container = makeContainer();
    await capabilitiesOnStart(container);

    expect(
      container.read(chatRepositoryProvider),
      isA<PaperlessNgxChatRepository>(),
    );
    expect(container.read(calendarRepositoryProvider), isNull);
    expect(container.read(semanticSearchRepositoryProvider), isNull);
    expect(
      container.read(documentNotesRepositoryProvider),
      isA<PaperlessNgxDocumentNotesRepository>(),
    );
    expect(
      container.read(shareLinksRepositoryProvider),
      isA<PaperlessNgxShareLinksRepository>(),
    );
    expect(
      container.read(trashRepositoryProvider),
      isA<PaperlessNgxTrashRepository>(),
    );
  });

  test('Saved Views follow view_savedview', () {
    Capabilities withPermissions(Set<String> permissions) =>
        Capabilities.deriveNgx(
          PaperlessNgxProfile(
            user: const SessionUser(username: 'casey'),
            permissions: {ngxViewDocumentPermission, ...permissions},
          ),
        );

    expect(withPermissions({}).canReadSavedViews, isFalse);
    expect(
      withPermissions({ngxViewSavedViewPermission}).canReadSavedViews,
      isTrue,
    );
    expect(
      Capabilities.deriveNgx(
        const PaperlessNgxProfile(
          user: SessionUser(username: 'admin'),
          isSuperuser: true,
        ),
      ).canReadSavedViews,
      isTrue,
    );
  });

  test('saving, renaming and deleting Saved Views follow their '
      'permissions', () {
    SavedViewRights withPermissions(Set<String> permissions) =>
        Capabilities.deriveNgx(
          PaperlessNgxProfile(
            user: const SessionUser(username: 'casey'),
            permissions: {ngxViewDocumentPermission, ...permissions},
          ),
        ).savedViewRights;
    List<bool> flags(SavedViewRights r) => [r.add, r.change, r.delete];

    expect(flags(withPermissions({ngxViewSavedViewPermission})), [
      false,
      false,
      false,
    ]);
    expect(
      flags(
        withPermissions({
          ngxViewSavedViewPermission,
          ngxAddSavedViewPermission,
          ngxDeleteSavedViewPermission,
        }),
      ),
      [true, false, true],
    );
    expect(flags(withPermissions({ngxChangeSavedViewPermission})), [
      false,
      false,
      false,
    ], reason: 'without reading them, there is nothing to change');
    expect(
      flags(
        Capabilities.deriveNgx(
          const PaperlessNgxProfile(
            user: SessionUser(username: 'admin'),
            isSuperuser: true,
          ),
        ).savedViewRights,
      ),
      [true, true, true],
    );
    expect(
      Capabilities.deriveNgx(
        const PaperlessNgxProfile(
          user: SessionUser(username: 'admin'),
          isSuperuser: true,
        ),
      ).savedViewRights.pin,
      isFalse,
      reason:
          'the sidebar lives in the UI settings, which the app leaves alone',
    );
  });

  test('the Instance Type decides which functions exist at all', () {
    expect(InstanceType.paperlessAi.hasSemanticSearch, isTrue);
    expect(InstanceType.paperlessAi.hasCalendar, isTrue);
    expect(InstanceType.paperlessAi.chatIsOptional, isFalse);
    expect(InstanceType.paperlessNgx.hasSemanticSearch, isFalse);
    expect(InstanceType.paperlessNgx.hasCalendar, isFalse);
    expect(InstanceType.paperlessNgx.chatIsOptional, isTrue);
  });
}
