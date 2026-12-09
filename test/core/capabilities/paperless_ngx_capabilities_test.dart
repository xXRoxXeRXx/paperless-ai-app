import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/paperless_ngx_auth.dart';
import 'package:paperless_ai/core/instance/session_info.dart';
import 'package:paperless_ai/features/calendar/data/calendar_repository.dart';
import 'package:paperless_ai/features/chat/data/chat_repository.dart';
import 'package:paperless_ai/features/documents/data/document_notes_repository.dart';
import 'package:paperless_ai/features/documents/data/semantic_search_repository.dart';
import 'package:paperless_ai/features/documents/data/share_links_repository.dart';
import 'package:paperless_ai/features/trash/data/trash_repository.dart';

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

      expect(caps.archiveChat, unsupported);
      expect(caps.documentChat, unsupported);
      expect(caps.calendar, unsupported);
      expect(caps.trash, unsupported);
      expect(caps.canWrite, isFalse);
      expect(caps.canDelete, isFalse);
      expect(caps.canManageMetadata, isFalse);
      expect(caps.canManageMetadataItem(), isFalse);
      expect(caps.canReadNotes, isFalse);
      expect(caps.canAddNote(), isFalse);
      expect(caps.canShareLinks(), isFalse);
      expect(caps.shareLinksOverview, isFalse);
      expect(caps.canDownloadZip, isFalse);
      expect(caps.canTrackProcessing, isFalse);
      expect(caps.canEditDocument(), isFalse);
      expect(caps.canDeleteDocument(), isFalse);
      expect(caps.canRestoreDocument(), isFalse);
      expect(caps.hasLibraries, isFalse);
      expect(caps.libraries, isEmpty);
    },
  );

  test('a Paperless-AI version gate never applies to Paperless-ngx', () {
    // 9.9.9 is past every Paperless-AI gate.
    final caps = Capabilities.deriveNgx(
      const PaperlessNgxProfile(
        user: SessionUser(username: 'casey'),
        permissions: {ngxViewDocumentPermission},
        version: '9.9.9',
      ),
    );
    expect(caps.canDownloadZip, isFalse);
    expect(caps.canReadNotes, isFalse);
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
        container.read(paperlessNgxClientProvider)!.getJson('/api/tags/'),
        throwsA(isA<ForbiddenError>()),
      );
      await pumpEventQueue();
      final after = await container.read(capabilitiesProvider.future);

      expect(profileReads(), 2);
      expect(after!.canRead, isTrue);
    },
  );

  test(
    'Chat, Calendar and the Paperless-AI-only repositories are null',
    () async {
      final container = makeContainer();
      await capabilitiesOnStart(container);

      expect(container.read(chatRepositoryProvider), isNull);
      expect(container.read(calendarRepositoryProvider), isNull);
      expect(container.read(semanticSearchRepositoryProvider), isNull);
      expect(container.read(documentNotesRepositoryProvider), isNull);
      expect(container.read(shareLinksRepositoryProvider), isNull);
      expect(container.read(trashRepositoryProvider), isNull);
    },
  );

  test('the Instance Type decides which functions exist at all', () {
    expect(InstanceType.paperlessAi.hasChat, isTrue);
    expect(InstanceType.paperlessAi.hasCalendar, isTrue);
    expect(InstanceType.paperlessNgx.hasChat, isFalse);
    expect(InstanceType.paperlessNgx.hasCalendar, isFalse);
  });
}
