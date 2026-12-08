import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/connection/user_avatar_provider.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/session_info.dart';

import '../../support/fake_instance.dart';
import '../../support/test_container.dart';

class _StubCapabilitiesController extends CapabilitiesController {
  _StubCapabilitiesController(this._avatarUrl);

  final AvatarPath? _avatarUrl;

  @override
  Future<Capabilities?> build() async => Capabilities(
    archiveMode: ArchiveMode.builtIn,
    instanceVersion: '4.8.0',
    canRead: true,
    archiveChat: Access.available,
    documentChat: Access.available,
    upload: Access.available,
    hasLibraries: true,
    user: SessionUser(username: 'anna', avatarUrl: _avatarUrl),
  );
}

void main() {
  late FakeInstance instance;

  ProviderContainer containerWithAvatarUrl(String? rawAvatarUrl) {
    final session = SessionInfo.tryParse({
      'version': '4.8.0',
      'authenticated': true,
      'setupRequired': false,
      'user': {'username': 'anna', 'avatarUrl': rawAvatarUrl},
    });
    final client = InstanceClient(
      url: InstanceUrl.parse(FakeInstance.baseUrl),
      apiKey: FakeInstance.validKey,
      httpAdapter: instance,
    );
    return testContainer(
      instance: instance,
      overrides: [
        instanceClientProvider.overrideWithValue(client),
        capabilitiesProvider.overrideWith(
          () => _StubCapabilitiesController(session?.user?.avatarUrl),
        ),
      ],
    );
  }

  Future<Object?> loadAvatar(ProviderContainer container) async {
    await container.read(capabilitiesProvider.future);
    return container.read(userAvatarProvider.future);
  }

  setUp(() {
    instance = FakeInstance();
    instance.keys[FakeInstance.validKey] = const FakeApiKey(hasAvatar: true);
  });

  group('userAvatarProvider', () {
    test('fetches bytes for a valid relative /api/users/ avatarUrl', () async {
      final container = containerWithAvatarUrl(
        '/api/users/2/avatar?v=0123456789ab',
      );

      final bytes = await loadAvatar(container);

      expect(bytes, FakeInstance.avatarBytes);
      expect(instance.requests, hasLength(1));
      expect(instance.requests.single.uri.path, '/api/users/2/avatar');
      expect(instance.requests.single.uri.queryParameters, {
        'v': '0123456789ab',
      });
    });

    test('returns null when the Instance responds with an error', () async {
      instance.keys[FakeInstance.validKey] = const FakeApiKey(hasAvatar: false);
      final container = containerWithAvatarUrl('/api/users/2/avatar');

      final bytes = await loadAvatar(container);

      expect(bytes, isNull);
      expect(instance.requests, hasLength(1));
    });

    for (final rejected in [
      'http://[::1',
      'https://evil.example/api/users/2/avatar',
      '/api/documents/1/file',
      '/api/users/2/../../api-keys',
    ]) {
      test(
        'returns null without requesting for rejected avatarUrl "$rejected"',
        () async {
          final container = containerWithAvatarUrl(rejected);

          final bytes = await loadAvatar(container);

          expect(bytes, isNull);
          expect(instance.requests, isEmpty);
        },
      );
    }

    test('caches fetched bytes for the active Account and clears them when '
        'avatarUrl becomes null', () async {
      final container = containerWithAvatarUrl('/api/users/2/avatar');
      final accountId = container.read(activeAccountIdProvider);

      final bytes = await loadAvatar(container);
      expect(bytes, FakeInstance.avatarBytes);
      expect(
        await container.read(cachedAccountAvatarProvider(accountId).future),
        FakeInstance.avatarBytes,
      );

      final cleared = containerWithAvatarUrl(null);
      expect(await loadAvatar(cleared), isNull);
      expect(
        await cleared.read(
          cachedAccountAvatarProvider(cleared.read(activeAccountIdProvider))
              .future,
        ),
        isNull,
      );
    });
  });
}
