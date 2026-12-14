import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/session_info.dart';

Map<String, Object?> _sessionJson({Object? avatarUrl}) => {
  'version': '4.8.0',
  'authenticated': true,
  'setupRequired': false,
  'user': {
    'username': 'anna',
    'displayName': 'Anna Schmidt',
    'avatarUrl': avatarUrl,
    'role': 'member',
  },
};

void main() {
  group('SessionInfo.tryParse avatarUrl', () {
    test('keeps a valid relative /api/users/ avatar path with query', () {
      final session = SessionInfo.tryParse(
        _sessionJson(avatarUrl: '/api/users/2/avatar?v=0123456789ab'),
      );

      expect(session?.user?.avatarUrl?.path, '/api/users/2/avatar');
      expect(session?.user?.avatarUrl?.queryParameters, {'v': '0123456789ab'});
    });

    test('keeps a valid relative /api/users/ avatar path without query', () {
      final session = SessionInfo.tryParse(
        _sessionJson(avatarUrl: '/api/users/2/avatar'),
      );

      expect(session?.user?.avatarUrl?.path, '/api/users/2/avatar');
      expect(session?.user?.avatarUrl?.queryParameters, isEmpty);
    });

    for (final invalid in [
      // Malformed URIs and invalid UTF-8 percent-encoding
      'http://[::1',
      '://bad',
      ':bad',
      'http://example.com:notaport/api/users/2/avatar',
      '/api/users/%FF/avatar',
      '/api/users/2/avatar?v=%FF',
      // Cross-origin / scheme-relative / scheme-bearing URIs
      'https://evil.example/api/users/2/avatar',
      'http://evil.example/api/users/2/avatar',
      '//evil.example/api/users/2/avatar',
      'javascript:alert(1)',
      // Non-avatar paths
      '/api/documents/1/file',
      '/api/api-keys',
      '/api/users',
      'api/users/2/avatar',
      // Path traversal
      '/api/users/2/../../api-keys',
      '/api/users/../api-keys',
      '/api/users/%2e%2e/api-keys',
      '/api/users/2/..%2f..%2fapi-keys',
      r'/api/users/2\..\..\api-keys',
    ]) {
      test('drops invalid avatarUrl "$invalid"', () {
        final session = SessionInfo.tryParse(_sessionJson(avatarUrl: invalid));

        expect(session?.user?.avatarUrl, isNull);
      });
    }
  });

  group('SessionInfo.tryParse archive.hasTrash', () {
    test('is true when archive.capabilities.trash is "native"', () {
      final session = SessionInfo.tryParse({
        ..._sessionJson(),
        'archive': {
          'mode': 'builtin',
          'capabilities': {'libraries': true, 'trash': 'native'},
        },
      });

      expect(session?.archive?.hasTrash, isTrue);
    });

    test('is false when archive.capabilities.trash is "external"', () {
      final session = SessionInfo.tryParse({
        ..._sessionJson(),
        'archive': {
          'mode': 'paperless',
          'capabilities': {'libraries': false, 'trash': 'external'},
        },
      });

      expect(session?.archive?.hasTrash, isFalse);
    });

    test('is false when archive.capabilities.trash is absent', () {
      final session = SessionInfo.tryParse({
        ..._sessionJson(),
        'archive': {
          'mode': 'builtin',
          'capabilities': {'libraries': true},
        },
      });

      expect(session?.archive?.hasTrash, isFalse);
    });
  });
  group('SessionInfo.tryParse archive.deletesToTrash', () {
    bool? parse(Object? trash) => SessionInfo.tryParse({
      ..._sessionJson(),
      'archive': {
        'mode': trash == 'external' ? 'paperless' : 'builtin',
        'capabilities': {'libraries': false, 'trash': ?trash},
      },
    })?.archive?.deletesToTrash;

    test('is true for a native Trash and for the external Paperless-ngx '
        'Trash in Companion Mode', () {
      expect(parse('native'), isTrue);
      expect(parse('external'), isTrue);
    });

    test('is false without a Trash or with an unknown kind', () {
      expect(parse(null), isFalse);
      expect(parse('none'), isFalse);
    });
  });

  group('SessionInfo.tryParse archive.shareLinks', () {
    SessionInfo? parse(Map<String, Object?> archive) =>
        SessionInfo.tryParse({..._sessionJson(), 'archive': archive});

    test('is true when the Built-in Archive reports shareLinks: true', () {
      final session = parse({
        'mode': 'builtin',
        'capabilities': {'libraries': true},
        'shareLinks': true,
      });

      expect(session?.archive?.shareLinks, isTrue);
    });

    test('is false when shareLinks is false', () {
      final session = parse({'mode': 'builtin', 'shareLinks': false});

      expect(session?.archive?.shareLinks, isFalse);
    });

    test('is false when shareLinks is absent (Paperless-AI 4.8.0)', () {
      final session = parse({'mode': 'builtin'});

      expect(session?.archive?.shareLinks, isFalse);
    });
  });

  group('SessionInfo.tryParse archive.shareLinkList', () {
    SessionInfo? parse(Map<String, Object?> archive) =>
        SessionInfo.tryParse({..._sessionJson(), 'archive': archive});

    test('is true when the Built-in Archive reports shareLinkList: true', () {
      final session = parse({
        'mode': 'builtin',
        'capabilities': {'libraries': true},
        'shareLinks': true,
        'shareLinkList': true,
      });

      expect(session?.archive?.shareLinkList, isTrue);
    });

    test('is false when shareLinkList is false', () {
      final session = parse({'mode': 'builtin', 'shareLinkList': false});

      expect(session?.archive?.shareLinkList, isFalse);
    });

    test('is false when shareLinkList is absent (Paperless-AI 4.8.x)', () {
      final session = parse({'mode': 'builtin', 'shareLinks': true});

      expect(session?.archive?.shareLinkList, isFalse);
    });
  });

  group('SessionInfo.tryParse login', () {
    Map<String, Object?> withLogin(Object? login) => {
      ..._sessionJson(),
      'login': login,
    };

    test('apps may sign in with single sign-on under the admin label', () {
      final session = SessionInfo.tryParse(
        withLogin({
          'password': true,
          'sso': ' Sign in with Keycloak ',
          'appSso': true,
        }),
      );

      expect(session?.appSso, isTrue);
      expect(session?.ssoLabel, 'Sign in with Keycloak');
    });

    test('single sign-on for the browser only is no app sign-in', () {
      final session = SessionInfo.tryParse(
        withLogin({'password': true, 'sso': 'SSO', 'appSso': false}),
      );

      expect(session?.appSso, isFalse);
    });

    for (final login in [
      null,
      'yes',
      <String, Object?>{},
      {'appSso': 'true'},
    ]) {
      test('no app sign-in from $login', () {
        final session = SessionInfo.tryParse(withLogin(login));

        expect(session?.appSso, isFalse);
        expect(session?.ssoLabel, isNull);
      });
    }
  });
}
