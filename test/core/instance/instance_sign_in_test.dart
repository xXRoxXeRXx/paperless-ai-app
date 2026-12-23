import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_client_factory.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_sign_in.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

import '../../support/client_certificates.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/fake_sso_browser.dart';

const _robin = FakeNgxUser(
  id: 4,
  username: 'robin',
  password: 'another-secret-password',
  token: 'fedcba9876543210fedcba9876543210fedcba98',
  mfaCode: '246810',
);

/// A request with the Client Certificate its connection presents.
typedef _Sent = ({ClientCertificate? certificate, RequestOptions request});

/// Passes requests on to [target], noting what each was sent with.
class _RecordingAdapter implements HttpClientAdapter {
  _RecordingAdapter(this.target, this.certificate, this.sent);

  final HttpClientAdapter target;
  final ClientCertificate? certificate;
  final List<_Sent> sent;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    sent.add((certificate: certificate, request: options));
    return target.fetch(options, requestStream, cancelFuture);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late List<_Sent> sent;

  setUp(() => sent = []);

  InstanceSignIn signInAt(
    HttpClientAdapter target,
    InstanceType type,
    ConnectionSettings settings, {
    FakeSsoBrowser? browser,
  }) => InstanceSignIn(
    type: type,
    settings: settings,
    clients: InstanceClientFactory(
      httpAdapters: (certificate, {required plainHttp}) =>
          _RecordingAdapter(target, certificate, sent),
    ),
    browser: browser ?? FakeSsoBrowser((_) => fail('opened the browser')),
    deviceName: () async => 'Pixel 8',
  );

  Matcher signedIn(InstanceType type, KeyOrigin origin) =>
      isA<SignedIn>().having(
        (o) => (o.credentials.instanceType, o.credentials.keyOrigin),
        'type and origin',
        (type, origin),
      );

  group('Paperless-AI', () {
    late FakeInstance instance;
    late FakeSsoBrowser browser;
    late InstanceSignIn signIn;

    setUp(() {
      instance = FakeInstance(version: '4.10.0')
        ..appSso = true
        ..ssoLabel = 'Company login';
      browser = FakeSsoBrowser(instance.authorizeApp);
      signIn = signInAt(
        instance,
        InstanceType.paperlessAi,
        ConnectionSettings(InstanceUrl.parse(FakeInstance.baseUrl)),
        browser: browser,
      );
    });

    test('a password sign-in hands out an issued, revocable API Key without '
        'using it', () async {
      final outcome = await signIn.withPassword(
        username: FakeInstance.validUsername,
        password: FakeInstance.validPassword,
      );

      expect(outcome, signedIn(InstanceType.paperlessAi, KeyOrigin.issued));
      final credentials = (outcome as SignedIn).credentials;
      expect(credentials.revocable, isTrue);
      expect(instance.keys, contains(credentials.apiKey));
      // The check is up to ConnectionController.connect.
      expect(sent.map((s) => s.request.uri.path), ['/api/auth/token']);
    });

    test('a two-factor challenge finishes with the code', () async {
      instance.twoFactorRequired = true;
      final outcome = await signIn.withPassword(
        username: FakeInstance.validUsername,
        password: FakeInstance.validPassword,
      );
      final challenge = (outcome as TwoFactorRequired).challenge;

      final credentials = await signIn.verifyTwoFactor(
        challenge,
        FakeInstance.validTwoFactorCode,
      );

      expect(instance.keys, contains(credentials.apiKey));
      expect(credentials.revocable, isTrue);
    });

    test('offers its own single sign-on, which hands out an issued '
        'API Key', () async {
      final offers = await signIn.fetchSsoOffers();
      expect(offers, [const AppSsoOffer(label: 'Company login')]);

      final outcome = await signIn.withSso(offers.single);

      expect(outcome, signedIn(InstanceType.paperlessAi, KeyOrigin.issued));
    });

    test('offers no single sign-on when it cannot be asked', () async {
      instance.networkFailure = FakeNetworkFailure.timeout;

      expect(await signIn.fetchSsoOffers(), isEmpty);
    });
  });

  group('Paperless-ngx', () {
    late FakeNgxInstance ngx;
    late FakeSsoBrowser browser;

    setUp(() {
      ngx = FakeNgxInstance(
        version: '3.0.0',
        apiVersions: {9, 10},
        users: [FakeNgxInstance.defaultUser, _robin],
      )..ssoProviders = [const FakeNgxSsoProvider()];
      browser = FakeSsoBrowser(ngx.authorize);
    });

    InstanceSignIn signIn([ConnectionSettings? settings]) => signInAt(
      ngx,
      InstanceType.paperlessNgx,
      settings ??
          ConnectionSettings(InstanceUrl.parse(FakeNgxInstance.baseUrl)),
      browser: browser,
    );

    test('a password sign-in hands out the API Token, never revocable, without '
        'using it', () async {
      final outcome = await signIn().withPassword(
        username: FakeNgxInstance.validUsername,
        password: FakeNgxInstance.validPassword,
      );

      final credentials = (outcome as SignedIn).credentials;
      expect(credentials.instanceType, InstanceType.paperlessNgx);
      expect(credentials.apiKey, FakeNgxInstance.validToken);
      expect(credentials.revocable, isFalse);
      expect(sent.map((s) => s.request.uri.path), ['/api/token/']);
    });

    test('a two-factor challenge refuses a wrong code and finishes with the '
        'right one', () async {
      final outcome = await signIn().withPassword(
        username: _robin.username,
        password: _robin.password,
      );
      final challenge = (outcome as TwoFactorRequired).challenge;

      await expectLater(
        signIn().verifyTwoFactor(challenge, '000000'),
        throwsA(isA<InvalidTwoFactorCodeError>()),
      );
      final credentials = await signIn().verifyTwoFactor(
        challenge,
        _robin.mfaCode!,
      );

      expect(credentials.apiKey, _robin.token);
    });

    test('single sign-on with a two-factor code hands out the API '
        'Token', () async {
      ngx.ssoUser = _robin;
      final offers = await signIn().fetchSsoOffers();
      final outcome = await signIn().withSso(offers.single);
      final challenge = (outcome as TwoFactorRequired).challenge;

      final credentials = await signIn().verifyTwoFactor(
        challenge,
        _robin.mfaCode!,
      );

      expect(credentials.apiKey, _robin.token);
      expect(credentials.revocable, isFalse);
    });

    test('the identity provider gets no Client Certificate and no Proxy '
        'Headers, the Instance both', () async {
      final certificate = await testClientCertificate();
      final at = signIn(
        ConnectionSettings(
          InstanceUrl.parse(FakeNgxInstance.baseUrl),
          proxyHeaders: ProxyHeaders.parse([('X-Proxy-Auth', 'proxy-secret')]),
          clientCertificate: certificate,
        ),
      );
      final offers = await at.fetchSsoOffers();

      expect(
        await at.withSso(offers.single),
        signedIn(InstanceType.paperlessNgx, KeyOrigin.issued),
      );

      final idpHost = Uri.parse(FakeNgxInstance.idpBaseUrl).host;
      bool toProvider(_Sent s) => s.request.uri.host == idpHost;
      expect(sent.where(toProvider), hasLength(2));
      for (final s in sent) {
        expect(s.certificate, toProvider(s) ? isNull : same(certificate));
        expect(
          s.request.headers['X-Proxy-Auth'],
          toProvider(s) ? isNull : 'proxy-secret',
        );
      }
    });
  });

  test('outcomes and challenges print no secret', () {
    final printed = [
      const TwoFactorRequired(TicketChallenge('s3cret')),
      const TwoFactorRequired(
        CredentialsChallenge(username: 'alex', password: 's3cret'),
      ),
      const TwoFactorRequired(SsoSessionChallenge('s3cret')),
      SignedIn(
        Credentials(
          url: InstanceUrl.parse(FakeInstance.baseUrl),
          apiKey: 's3cret',
        ),
      ),
    ].join('\n');

    expect(printed, isNot(contains('s3cret')));
  });
}
