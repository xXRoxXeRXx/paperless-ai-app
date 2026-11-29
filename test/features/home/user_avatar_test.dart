import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/session_info.dart';
import 'package:paperless_ai/features/home/presentation/user_avatar.dart';

import '../../support/fake_instance.dart';
import '../../support/test_container.dart';

class _StubCapabilitiesController extends CapabilitiesController {
  _StubCapabilitiesController(this._avatarUrl);

  final String? _avatarUrl;

  @override
  Future<Capabilities?> build() async => Capabilities(
    archiveMode: ArchiveMode.builtIn,
    instanceVersion: '4.8.0',
    canRead: true,
    archiveChat: Access.available,
    documentChat: Access.available,
    upload: Access.available,
    hasLibraries: true,
    username: 'anna',
    avatarUrl: _avatarUrl,
  );
}

void main() {
  late FakeInstance instance;

  ProviderContainer containerWithAvatarUrl(String? avatarUrl) {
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
          () => _StubCapabilitiesController(avatarUrl),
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

    for (final malformed in [
      'http://[::1',
      '://bad',
      '/api/users/%FF/avatar',
      '/api/users/2/avatar?v=%FF',
    ]) {
      test(
        'returns null without requesting for malformed avatarUrl "$malformed"',
        () async {
          final container = containerWithAvatarUrl(malformed);

          final bytes = await loadAvatar(container);

          expect(bytes, isNull);
          expect(instance.requests, isEmpty);
        },
      );
    }

    for (final crossOrigin in [
      'https://evil.example/api/users/2/avatar',
      'http://evil.example/api/users/2/avatar',
      '//evil.example/api/users/2/avatar',
    ]) {
      test(
        'returns null without requesting for cross-origin avatarUrl "$crossOrigin"',
        () async {
          final container = containerWithAvatarUrl(crossOrigin);

          final bytes = await loadAvatar(container);

          expect(bytes, isNull);
          expect(instance.requests, isEmpty);
        },
      );
    }

    for (final nonAvatar in [
      '/api/documents/1/file',
      '/api/api-keys',
      '/api/users',
      '/api/users/2/../../api-keys',
      '/api/users/%2e%2e/api-keys',
      '/api/users/2/..%2f..%2fapi-keys',
      r'/api/users/2\..\..\api-keys',
    ]) {
      test(
        'returns null without requesting for non-avatar or traversal path "$nonAvatar"',
        () async {
          final container = containerWithAvatarUrl(nonAvatar);

          final bytes = await loadAvatar(container);

          expect(bytes, isNull);
          expect(instance.requests, isEmpty);
        },
      );
    }
  });
}
