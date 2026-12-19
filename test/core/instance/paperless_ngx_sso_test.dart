import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/paperless_ngx_sso.dart';
import 'package:paperless_ai/core/instance/proxy_headers.dart';

import '../../support/fake_ngx_instance.dart';

void main() {
  const keycloak = FakeNgxSsoProvider();
  final discovery = Uri.parse(
    '${FakeNgxInstance.idpBaseUrl}/.well-known/openid-configuration',
  );
  final provider = NgxSsoProvider(
    id: keycloak.id,
    name: keycloak.name,
    clientId: keycloak.clientId,
    openIdConfigurationUrl: discovery,
  );

  late FakeNgxInstance ngx;
  late PaperlessNgxHeadless headless;
  late IdentityProviderClient idp;

  setUp(() {
    ngx = FakeNgxInstance(version: '3.0.0', apiVersions: {9, 10})
      ..ssoProviders = [keycloak];
    headless = PaperlessNgxHeadless(
      url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
      httpAdapter: ngx,
    );
    idp = IdentityProviderClient(httpAdapter: ngx);
    addTearDown(headless.close);
    addTearDown(idp.close);
  });

  /// Signs in at the fake provider as the browser would and returns the
  /// `id_token` for [provider].
  Future<String> idTokenFromProvider() async {
    final endpoints = await idp.fetchDiscovery(discovery);
    final pkce = SsoPkce.create();
    final url = ssoAuthorizationUrl(
      authorizationEndpoint: endpoints.authorization,
      provider: provider,
      scope: 'openid',
      pkce: pkce,
    );
    return idp.exchangeCode(
      tokenEndpoint: endpoints.token,
      clientId: provider.clientId,
      code: ngx.authorize(url),
      verifier: pkce.verifier,
    );
  }

  group('PKCE', () {
    test('the challenge is the S256 hash of the verifier', () {
      // Computed independently (Python hashlib, base64url without padding).
      expect(
        SsoPkce.challengeOf('dBjftJeZ4CVP-mB92K27uhbUJU2p1-oc5_7u8rx8yzMs'),
        'ut7Jj53emEMUrPiaF6l9SNCY0_M0HS2B5HH28ztMG6M',
      );
    });

    test('fresh values are long enough, URL-safe and differ', () {
      final a = SsoPkce.create(Random(1));
      final b = SsoPkce.create(Random(2));

      expect(a.verifier.length, inInclusiveRange(43, 128));
      expect(a.verifier, matches(RegExp(r'^[A-Za-z0-9_-]+$')));
      expect(a.state, matches(RegExp(r'^[A-Za-z0-9_-]{16,}$')));
      expect(a.challenge, SsoPkce.challengeOf(a.verifier));
      expect(a.verifier, isNot(b.verifier));
      expect(a.state, isNot(b.state));
    });

    test('never prints its secrets', () {
      final pkce = SsoPkce.create();

      expect('$pkce', isNot(contains(pkce.verifier)));
      expect('$pkce', isNot(contains(pkce.state)));
    });
  });

  group('authorization request and callback', () {
    final pkce = SsoPkce.create(Random(3));

    test('asks for a code with PKCE, back to the app', () {
      final url = ssoAuthorizationUrl(
        authorizationEndpoint: Uri.parse('https://idp.example/auth?kc=1'),
        provider: provider,
        scope: 'openid profile',
        pkce: pkce,
      );

      expect(url.host, 'idp.example');
      expect(url.queryParameters, {
        'kc': '1',
        'client_id': 'paperless',
        'redirect_uri': 'io.github.xxroxxerxx.paperlessai:/oauth/callback',
        'response_type': 'code',
        'scope': 'openid profile',
        'state': pkce.state,
        'code_challenge': pkce.challenge,
        'code_challenge_method': 'S256',
      });
    });

    test('the redirect URI has a scheme RFC 3986 allows', () {
      expect(
        Uri.parse(ssoRedirectUri).scheme,
        matches(RegExp(r'^[a-z][a-z0-9+.-]*$')),
      );
    });

    test('takes the code of this sign-in', () {
      final callback = Uri.parse(
        '$ssoRedirectUri?code=abc&state=${pkce.state}',
      );

      expect(ssoCodeFromCallback(callback, pkce), 'abc');
    });

    test('refuses a callback of another sign-in', () {
      final callback = Uri.parse('$ssoRedirectUri?code=abc&state=other');

      expect(
        () => ssoCodeFromCallback(callback, pkce),
        throwsA(
          isA<SsoProviderError>().having(
            (e) => e.code,
            'code',
            'state_mismatch',
          ),
        ),
      );
    });

    test("passes on the provider's error", () {
      final callback = Uri.parse(
        '$ssoRedirectUri?error=access_denied&error_description=No&'
        'state=${pkce.state}',
      );

      expect(
        () => ssoCodeFromCallback(callback, pkce),
        throwsA(
          isA<SsoProviderError>()
              .having((e) => e.code, 'code', 'access_denied')
              .having((e) => e.description, 'description', 'No'),
        ),
      );
    });

    test('refuses a callback without a code', () {
      final callback = Uri.parse('$ssoRedirectUri?state=${pkce.state}');

      expect(
        () => ssoCodeFromCallback(callback, pkce),
        throwsA(isA<SsoProviderError>()),
      );
    });
  });

  group('providers', () {
    test(
      'lists the OpenID Connect providers the Instance offers apps',
      () async {
        ngx.ssoProviders = [
          keycloak,
          const FakeNgxSsoProvider(
            id: 'authentik',
            name: 'Authentik',
            clientId: 'pl',
          ),
        ];

        final providers = await headless.fetchProviders();

        expect(providers, [
          provider,
          NgxSsoProvider(
            id: 'authentik',
            name: 'Authentik',
            clientId: 'pl',
            openIdConfigurationUrl: discovery,
          ),
        ]);
      },
    );

    test('leave out a provider not reached over HTTPS or with credentials in '
        'its discovery URL', () async {
      ngx.ssoProviders = [
        keycloak,
        const FakeNgxSsoProvider(
          id: 'plain',
          openIdConfigurationUrl:
              'http://idp.example/.well-known/openid-configuration',
        ),
        const FakeNgxSsoProvider(
          id: 'userinfo',
          openIdConfigurationUrl:
              'https://user:pass@idp.example/.well-known/openid-configuration',
        ),
        const FakeNgxSsoProvider(
          id: 'other',
          openIdConfigurationUrl: 'ftp://idp.example/openid-configuration',
        ),
      ];

      expect(await headless.fetchProviders(), [provider]);
    });

    test('none on an Instance without them', () async {
      ngx.ssoProviders = [];

      expect(await headless.fetchProviders(), isEmpty);
    });

    test(
      'none on Paperless-ngx before 3.0, which has no headless API',
      () async {
        ngx.version = '2.20.0';

        expect(await headless.fetchProviders(), isEmpty);
      },
    );

    test('none when the Instance cannot be asked', () async {
      ngx.serverErrorStatus = 502;

      expect(await headless.fetchProviders(), isEmpty);
    });

    test(
      'carry the Proxy Headers, without trailing slash or API version',
      () async {
        final proxied = PaperlessNgxHeadless(
          url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
          proxyHeaders: ProxyHeaders.parse([('X-Proxy-Auth', 'secret')]),
          httpAdapter: ngx,
        );
        addTearDown(proxied.close);

        await proxied.fetchProviders();

        final request = ngx.requests.last;
        expect(request.uri.path, '/api/auth/headless/app/v1/config');
        expect(request.headers['X-Proxy-Auth'], 'secret');
        expect('${request.headers['accept']}', isNot(contains('version')));
      },
    );
  });

  group('scope', () {
    test("is the one the Instance asks its provider for, read with a CSRF "
        'token and without following the redirect', () async {
      ngx.ssoScope = 'openid profile email groups';

      expect(
        await headless.fetchScope('keycloak'),
        'openid profile email groups',
      );
      final post = ngx.requests.last;
      expect(
        post.uri.path,
        '/api/auth/headless/browser/v1/auth/provider/redirect',
      );
      expect(post.headers['x-csrftoken'], FakeNgxInstance.csrfToken);
      expect(post.headers['referer'], FakeNgxInstance.baseUrl);
      expect(
        ngx.requests.where(
          (r) => r.uri.host != Uri.parse(FakeNgxInstance.baseUrl).host,
        ),
        isEmpty,
      );
    });

    test('is null when it cannot be read', () async {
      expect(await headless.fetchScope('unknown'), isNull);
      ngx.version = '2.20.0';
      expect(await headless.fetchScope('keycloak'), isNull);
    });
  });

  group('identity provider', () {
    test('hands out an id_token for a code proven with PKCE', () async {
      expect(await idTokenFromProvider(), startsWith('id-token-'));
      final tokenRequest = ngx.requests.last;
      expect(
        tokenRequest.uri.toString(),
        '${FakeNgxInstance.idpBaseUrl}/token',
      );
      expect(
        tokenRequest.headers.keys.map((k) => k.toLowerCase()),
        isNot(contains('authorization')),
      );
    });

    test('a code with the wrong verifier is refused', () async {
      final endpoints = await idp.fetchDiscovery(discovery);
      final pkce = SsoPkce.create();
      final code = ngx.authorize(
        ssoAuthorizationUrl(
          authorizationEndpoint: endpoints.authorization,
          provider: provider,
          scope: 'openid',
          pkce: pkce,
        ),
      );

      await expectLater(
        idp.exchangeCode(
          tokenEndpoint: endpoints.token,
          clientId: provider.clientId,
          code: code,
          verifier: SsoPkce.create().verifier,
        ),
        throwsA(
          isA<SsoProviderError>().having(
            (e) => e.code,
            'code',
            'invalid_grant',
          ),
        ),
      );
    });

    test("passes on the token endpoint's OAuth error", () async {
      ngx.idpTokenError = 'invalid_client';

      await expectLater(
        idTokenFromProvider(),
        throwsA(
          isA<SsoProviderError>().having(
            (e) => e.code,
            'code',
            'invalid_client',
          ),
        ),
      );
    });

    test('is only asked over HTTPS', () async {
      await expectLater(
        idp.fetchDiscovery(
          Uri.parse('http://idp.fake.ngx/.well-known/openid-configuration'),
        ),
        throwsA(isA<InsecureUrlError>()),
      );
      expect(ngx.requests, isEmpty);
    });

    test('a failure of the network is an InstanceError', () async {
      final failing = IdentityProviderClient(httpAdapter: _Unreachable());
      addTearDown(failing.close);

      await expectLater(
        failing.fetchDiscovery(discovery),
        throwsA(isA<UnreachableError>()),
      );
    });
  });

  group('API Token', () {
    test("is handed out for the provider's id_token", () async {
      final outcome = await headless.signInWithIdToken(
        providerId: 'keycloak',
        clientId: 'paperless',
        idToken: await idTokenFromProvider(),
      );

      expect(
        outcome,
        isA<NgxSsoSignedIn>().having(
          (o) => o.token,
          'token',
          FakeNgxInstance.validToken,
        ),
      );
      expect('$outcome', isNot(contains(FakeNgxInstance.validToken)));
    });

    test('a token the Instance does not accept is not accepted', () async {
      await expectLater(
        headless.signInWithIdToken(
          providerId: 'keycloak',
          clientId: 'paperless',
          idToken: 'forged',
        ),
        throwsA(isA<SsoNotAcceptedError>()),
      );
    });

    test('an account without a Paperless-ngx user is not accepted', () async {
      ngx.ssoUserLinked = false;

      await expectLater(
        headless.signInWithIdToken(
          providerId: 'keycloak',
          clientId: 'paperless',
          idToken: await idTokenFromProvider(),
        ),
        throwsA(isA<SsoNotAcceptedError>()),
      );
    });

    group('with two-factor sign-in', () {
      const robin = FakeNgxUser(
        id: 4,
        username: 'robin',
        password: 'another-secret-password',
        token: 'fedcba9876543210fedcba9876543210fedcba98',
        mfaCode: '246810',
      );

      setUp(() {
        ngx.users.add(robin);
        ngx.ssoUser = robin;
      });

      Future<String> sessionToken() async {
        final outcome = await headless.signInWithIdToken(
          providerId: 'keycloak',
          clientId: 'paperless',
          idToken: await idTokenFromProvider(),
        );
        return (outcome as NgxSsoTwoFactorRequired).sessionToken;
      }

      test('asks for the code, then hands out the API Token', () async {
        final session = await sessionToken();

        await expectLater(
          headless.confirmTwoFactor(sessionToken: session, code: '000000'),
          throwsA(isA<InvalidTwoFactorCodeError>()),
        );
        expect(
          await headless.confirmTwoFactor(
            sessionToken: session,
            code: '246810',
          ),
          robin.token,
        );
        expect(ngx.requests.last.headers['x-session-token'], session);
      });

      test('an expired session needs a new sign-in', () async {
        await expectLater(
          headless.confirmTwoFactor(sessionToken: 'gone', code: '246810'),
          throwsA(isA<TwoFactorTicketExpiredError>()),
        );
      });
    });
  });
}

class _Unreachable implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async => throw DioException.connectionError(
    requestOptions: options,
    reason: 'Failed host lookup',
  );

  @override
  void close({bool force = false}) {}
}
