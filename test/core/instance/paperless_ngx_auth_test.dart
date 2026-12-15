import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/paperless_ngx_auth.dart';
import 'package:paperless_ai/core/instance/paperless_ngx_client.dart';
import 'package:paperless_ai/core/instance/session_info.dart';

import '../../support/fake_instance.dart';
import '../../support/fake_ngx_instance.dart';

const _mfaUser = FakeNgxUser(
  id: 4,
  username: 'robin',
  password: 'another-secret-password',
  token: 'fedcba9876543210fedcba9876543210fedcba98',
  mfaCode: '246810',
);

void main() {
  PaperlessNgxAuth authFor(
    HttpClientAdapter adapter, {
    String url = FakeNgxInstance.baseUrl,
    String? token,
  }) => PaperlessNgxAuth(
    PaperlessNgxClient(
      url: InstanceUrl.parse(url),
      token: token,
      httpAdapter: adapter,
    ),
  );

  group('isPaperlessNgx', () {
    test('is true for a Paperless-ngx Instance', () async {
      expect(await authFor(FakeNgxInstance()).isPaperlessNgx(), isTrue);
    });

    test('is false for a Paperless-AI Instance', () async {
      final auth = authFor(FakeInstance(), url: FakeInstance.baseUrl);
      expect(await auth.isPaperlessNgx(), isFalse);
    });

    test('is false behind a proxy login page', () async {
      final ngx = FakeNgxInstance()..behindProxyLogin = true;
      expect(await authFor(ngx).isPaperlessNgx(), isFalse);
    });

    test('throws for a Paperless-ngx Instance older than 2.16.0', () async {
      final ngx = FakeNgxInstance(
        apiVersions: {for (var v = 1; v <= 8; v++) v},
      );
      await expectLater(
        authFor(ngx).isPaperlessNgx(),
        throwsA(isA<UnsupportedPaperlessNgxVersionError>()),
      );
    });
  });

  group('obtainToken', () {
    test('returns the API Token for username and password', () async {
      final token = await authFor(FakeNgxInstance()).obtainToken(
        username: FakeNgxInstance.validUsername,
        password: FakeNgxInstance.validPassword,
      );
      expect(token, FakeNgxInstance.validToken);
    });

    test('throws InvalidCredentialsError for a wrong password', () async {
      await expectLater(
        authFor(FakeNgxInstance()).obtainToken(
          username: FakeNgxInstance.validUsername,
          password: 'wrong',
        ),
        throwsA(isA<InvalidCredentialsError>()),
      );
    });

    test('returns null when a two-factor code is needed', () async {
      final auth = authFor(FakeNgxInstance(users: [_mfaUser]));
      final token = await auth.obtainToken(
        username: _mfaUser.username,
        password: _mfaUser.password,
      );
      expect(token, isNull);
    });

    test('throws InvalidCredentialsError for a refusal that mentions a code '
        'but not MFA', () async {
      final auth = authFor(
        _JsonAdapter({
          'non_field_errors': ['Invalid status code from the upstream proxy'],
        }, statusCode: 400),
      );
      await expectLater(
        auth.obtainToken(
          username: FakeNgxInstance.validUsername,
          password: FakeNgxInstance.validPassword,
        ),
        throwsA(isA<InvalidCredentialsError>()),
      );
    });

    test('throws InvalidTwoFactorCodeError for a wrong code', () async {
      final auth = authFor(FakeNgxInstance(users: [_mfaUser]));
      await expectLater(
        auth.obtainToken(
          username: _mfaUser.username,
          password: _mfaUser.password,
          code: '000000',
        ),
        throwsA(isA<InvalidTwoFactorCodeError>()),
      );
    });

    test('returns the API Token with the right code', () async {
      final auth = authFor(FakeNgxInstance(users: [_mfaUser]));
      final token = await auth.obtainToken(
        username: _mfaUser.username,
        password: _mfaUser.password,
        code: _mfaUser.mfaCode,
      );
      expect(token, _mfaUser.token);
    });
  });

  group('fetchUser', () {
    test('reads username and display name', () async {
      final user = await authFor(
        FakeNgxInstance(),
        token: FakeNgxInstance.validToken,
      ).fetchUser();
      expect(user.username, FakeNgxInstance.validUsername);
      expect(user.displayName, 'Casey Jones');
    });

    test('leaves out an empty display name', () async {
      final auth = authFor(
        FakeNgxInstance(users: [_mfaUser]),
        token: _mfaUser.token,
      );
      expect((await auth.fetchUser()).displayName, isNull);
    });

    test('fetchProfile reads permissions, role and the release', () async {
      final profile = await authFor(
        FakeNgxInstance(version: '2.18.1'),
        token: FakeNgxInstance.validToken,
      ).fetchProfile();
      expect(profile.permissions, contains(ngxViewDocumentPermission));
      expect(profile.isSuperuser, isFalse);
      expect(profile.user.role, UserRole.member);
      expect(profile.version, '2.18.1');
    });

    test('fetchProfile counts malformed permissions as none', () async {
      final profile = await authFor(
        _JsonAdapter({
          'user': {'username': 'casey', 'is_superuser': 'yes'},
          'permissions': [42, null, ngxAddDocumentPermission, {}],
        }),
        token: FakeNgxInstance.validToken,
      ).fetchProfile();
      expect(profile.permissions, {ngxAddDocumentPermission});
      expect(profile.isSuperuser, isFalse);
      expect(profile.version, isNull);
    });

    test('fetchProfile reads bare codenames, as Paperless-ngx sends them '
        '(#264)', () async {
      final profile = await authFor(
        _JsonAdapter({
          'user': {
            'id': 4,
            'username': 'sven',
            'is_staff': true,
            'is_superuser': false,
            'groups': [1],
          },
          'permissions': [
            'add_document',
            'view_document',
            'change_document',
            'delete_document',
          ],
        }),
        token: FakeNgxInstance.validToken,
      ).fetchProfile();
      expect(profile.isSuperuser, isFalse);
      expect(
        profile.permissions,
        containsAll({
          ngxAddDocumentPermission,
          ngxViewDocumentPermission,
          ngxChangeDocumentPermission,
          ngxDeleteDocumentPermission,
        }),
      );
    });

    test('fetchProfile drops an app label in front of a codename', () async {
      final profile = await authFor(
        _JsonAdapter({
          'user': {'username': 'casey'},
          'permissions': ['documents.add_document', 'auth.view_user'],
        }),
        token: FakeNgxInstance.validToken,
      ).fetchProfile();
      expect(profile.permissions, {'add_document', 'view_user'});
    });

    test(
      'fetchProfile reads the notes_enabled setting, on by default',
      () async {
        Future<bool> enabled(FakeNgxInstance ngx) async => (await authFor(
          ngx,
          token: FakeNgxInstance.validToken,
        ).fetchProfile()).notesEnabled;

        expect(await enabled(FakeNgxInstance()), isTrue);
        expect(
          await enabled(
            FakeNgxInstance()..uiSettings = {'notes_enabled': false},
          ),
          isFalse,
        );
        expect(
          await enabled(
            FakeNgxInstance()..uiSettings = {'notes_enabled': true},
          ),
          isTrue,
        );
      },
    );

    test('fetchProfile reads trash_delay, 30 days by default', () async {
      Future<int> delay(FakeNgxInstance ngx) async => (await authFor(
        ngx,
        token: FakeNgxInstance.validToken,
      ).fetchProfile()).trashDelayDays;

      expect(await delay(FakeNgxInstance()..uiSettings = {}), 30);
      expect(
        await delay(FakeNgxInstance()..uiSettings = {'trash_delay': 7}),
        7,
      );
      expect(
        await delay(FakeNgxInstance()..uiSettings = {'trash_delay': 'x'}),
        30,
      );
    });

    test('throws UnauthorizedError for an unknown API Token', () async {
      await expectLater(
        authFor(FakeNgxInstance(), token: 'nope').fetchUser(),
        throwsA(isA<UnauthorizedError>()),
      );
    });
  });
}

/// Answers every request with [body] as JSON and [statusCode], without an
/// `X-Version`.
class _JsonAdapter implements HttpClientAdapter {
  _JsonAdapter(this.body, {this.statusCode = 200});

  final Object? body;
  final int statusCode;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );

  @override
  void close({bool force = false}) {}
}
