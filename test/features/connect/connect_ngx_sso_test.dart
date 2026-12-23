import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_sign_in.dart';
import 'package:paperless_ai/core/instance/instance_type.dart';
import 'package:paperless_ai/core/instance/paperless_ngx_sso.dart';
import 'package:paperless_ai/core/instance/sso_browser.dart';
import 'package:paperless_ai/core/widgets/app_outlined_text_field.dart';
import 'package:paperless_ai/features/connect/presentation/connect_flow_controller.dart';

import '../../support/app_shell.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/fake_sso_browser.dart';
import '../../support/test_app.dart';
import '../../support/test_container.dart';

const _redirectUri = 'io.github.xxroxxerxx.paperlessai:/oauth/callback';

const _robin = FakeNgxUser(
  id: 4,
  username: 'robin',
  password: 'another-secret-password',
  token: 'fedcba9876543210fedcba9876543210fedcba98',
  mfaCode: '246810',
);

FakeNgxInstance _ngxWithSso() => FakeNgxInstance(
  version: '3.0.0',
  apiVersions: {9, 10},
  users: [FakeNgxInstance.defaultUser, _robin],
)..ssoProviders = [const FakeNgxSsoProvider()];

Finder _field(String label) => find.byWidgetPredicate(
  (w) => w is AppOutlinedTextField && w.label == label,
);

Future<void> _tapButton(WidgetTester tester, String label) async {
  final button = find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
  );
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

Future<void> _enterUrl(
  WidgetTester tester, {
  String connect = 'Connect to an Instance',
  String label = 'Instance URL',
  String next = 'Next',
}) async {
  await tester.tap(find.text(connect));
  await tester.pumpAndSettle();
  await tester.enterText(_field(label), FakeNgxInstance.baseUrl);
  await tester.tap(find.text(next));
  await tester.pumpAndSettle();
}

void main() {
  late FakeNgxInstance ngx;
  late FakeSsoBrowser browser;
  late FakeCredentialStore store;

  setUp(() {
    ngx = _ngxWithSso();
    browser = FakeSsoBrowser(ngx.authorize);
    store = FakeCredentialStore();
  });

  Future<void> pump(WidgetTester tester, {String locale = 'en'}) => pumpTestApp(
    tester,
    locale: Locale(locale),
    httpAdapter: ngx,
    store: store,
    overrides: [ssoBrowserProvider.overrideWithValue(browser)],
  );

  group('sign-in step', () {
    testWidgets('signs in with the provider the Instance offers', (
      tester,
    ) async {
      await pump(tester);
      await _enterUrl(tester);

      await _tapButton(tester, 'Sign in with Keycloak');

      expect(overviewScreen, findsOneWidget);
      expect(store.stored!.apiKey, FakeNgxInstance.validToken);
      expect(store.stored!.instanceType, InstanceType.paperlessNgx);
      final opened = browser.opened.single;
      expect(
        opened.toString(),
        startsWith('${FakeNgxInstance.idpBaseUrl}/authorize'),
      );
      expect(opened.queryParameters['redirect_uri'], _redirectUri);
      expect(opened.queryParameters['scope'], ngx.ssoScope);
      expect(
        ngx.requests.where(
          (r) => r.uri.path == '/api/token/' && r.method == 'POST',
        ),
        isEmpty,
      );
    });

    testWidgets('offers no single sign-on where the Instance has none', (
      tester,
    ) async {
      ngx.ssoProviders = [];
      await pump(tester);
      await _enterUrl(tester);

      expect(find.textContaining('Sign in with Keycloak'), findsNothing);
      expect(_field('Username'), findsOneWidget);
    });

    testWidgets('offers none before Paperless-ngx 3.0', (tester) async {
      ngx
        ..version = '2.20.0'
        ..apiVersions = {for (var v = 1; v <= 9; v++) v};
      await pump(tester);
      await _enterUrl(tester);

      expect(find.textContaining('Sign in with Keycloak'), findsNothing);
    });

    testWidgets('a user with two-factor sign-in enters the code next', (
      tester,
    ) async {
      ngx.ssoUser = _robin;
      await pump(tester);
      await _enterUrl(tester);

      await _tapButton(tester, 'Sign in with Keycloak');
      expect(_field('Verification code'), findsOneWidget);

      await tester.enterText(_field('Verification code'), '111111');
      await _tapButton(tester, 'Verify');
      expect(
        find.text(
          'That verification code is not valid. Check the code and try again.',
        ),
        findsOneWidget,
      );
      expect(store.stored, isNull);

      await tester.enterText(_field('Verification code'), _robin.mfaCode!);
      await _tapButton(tester, 'Verify');

      expect(store.stored?.apiKey, _robin.token);
    });

    testWidgets('closing the browser leaves the step as it was', (
      tester,
    ) async {
      browser.cancel = true;
      await pump(tester);
      await _enterUrl(tester);

      await _tapButton(tester, 'Sign in with Keycloak');

      expect(find.text('Could not sign in'), findsNothing);
      expect(find.text('Sign in with Keycloak'), findsOneWidget);
      expect(store.stored, isNull);
    });

    testWidgets('a provider that refuses the app explains the setup', (
      tester,
    ) async {
      ngx.idpTokenError = 'invalid_client';
      await pump(tester);
      await _enterUrl(tester);

      await _tapButton(tester, 'Sign in with Keycloak');

      expect(find.text('Could not sign in'), findsOneWidget);
      expect(find.textContaining('public client with PKCE'), findsOneWidget);
      expect(find.textContaining(_redirectUri), findsOneWidget);
      expect(store.stored, isNull);
    });

    testWidgets('a provider that says no names its reason', (tester) async {
      browser.providerError = 'access_denied';
      await pump(tester);
      await _enterUrl(tester);

      await _tapButton(tester, 'Sign in with Keycloak');

      expect(find.textContaining('(access_denied)'), findsOneWidget);
    });

    testWidgets('an account without a Paperless-ngx user is explained', (
      tester,
    ) async {
      ngx.ssoUserLinked = false;
      await pump(tester);
      await _enterUrl(tester);

      await _tapButton(tester, 'Sign in with Keycloak');

      expect(
        find.textContaining('Paperless-ngx did not accept this sign-in.'),
        findsOneWidget,
      );
      expect(store.stored, isNull);
    });

    testWidgets('is translated to German', (tester) async {
      ngx.ssoUserLinked = false;
      await pump(tester, locale: 'de');
      await _enterUrl(
        tester,
        connect: 'Mit einer Instanz verbinden',
        label: 'Adresse der Instanz',
        next: 'Weiter',
      );

      await _tapButton(tester, 'Mit Keycloak anmelden');

      expect(
        find.textContaining(
          'Paperless-ngx hat diese Anmeldung nicht angenommen.',
        ),
        findsOneWidget,
      );
    });
  });

  group('flow', () {
    late ProviderContainer container;

    ConnectFlowController flow() =>
        container.read(connectFlowControllerProvider.notifier);
    ConnectFlowState state() => container.read(connectFlowControllerProvider);

    setUp(() {
      container = testContainer(
        httpAdapter: ngx,
        store: store,
        overrides: [ssoBrowserProvider.overrideWithValue(browser)],
      );
      container.listen(connectFlowControllerProvider, (_, _) {});
    });

    test('Proxy Headers go to the Instance, never to the provider', () async {
      await flow().submitUrl(
        FakeNgxInstance.baseUrl,
        proxyHeaders: [('X-Proxy-Auth', 'proxy-secret')],
      );
      final provider = (state() as SignInStep).ssoProviders.single;

      expect(await flow().submitSso(provider), isTrue);

      final idpHost = Uri.parse(FakeNgxInstance.idpBaseUrl).host;
      final toProvider = ngx.requests.where((r) => r.uri.host == idpHost);
      final toInstance = ngx.requests.where((r) => r.uri.host != idpHost);
      expect(toProvider, isNotEmpty);
      for (final r in toProvider) {
        expect(
          r.headers.keys.map((k) => k.toLowerCase()),
          isNot(contains('x-proxy-auth')),
        );
      }
      for (final r in toInstance) {
        expect(r.headers['X-Proxy-Auth'], 'proxy-secret');
      }
      expect(store.stored!.proxyHeaders.isNotEmpty, isTrue);
      expect(
        container.read(connectionControllerProvider).value,
        isA<Connected>(),
      );
    });

    test('a provider the step does not offer is not signed in with', () async {
      await flow().submitUrl(FakeNgxInstance.baseUrl);
      ngx.requests.clear();
      final offered = (state() as SignInStep).ssoProviders.single;
      final other = NgxSsoProvider(
        id: 'other',
        name: offered.name,
        clientId: offered.clientId,
        openIdConfigurationUrl: offered.openIdConfigurationUrl,
      );

      expect(await flow().submitSso(other), isFalse);
      expect(browser.opened, isEmpty);
      expect(ngx.requests, isEmpty);
    });

    test('going back from the 2FA prompt keeps the providers', () async {
      ngx.ssoUser = _robin;
      await flow().submitUrl(FakeNgxInstance.baseUrl);
      final provider = (state() as SignInStep).ssoProviders.single;
      await flow().submitSso(provider);
      expect(
        state(),
        isA<TwoFactorStep>().having(
          (s) => s.challenge,
          'challenge',
          isA<SsoSessionChallenge>(),
        ),
      );

      flow().returnToCredentials();

      expect((state() as SignInStep).ssoProviders, [provider]);
    });

    test('an expired two-factor session needs a new sign-in', () async {
      ngx.ssoUser = _robin;
      await flow().submitUrl(FakeNgxInstance.baseUrl);
      await flow().submitSso((state() as SignInStep).ssoProviders.single);
      ngx.expireSsoSessions();

      expect(await flow().submitTwoFactor(_robin.mfaCode!), isFalse);

      expect(
        state(),
        isA<TwoFactorStep>()
            .having(
              (s) => s.requestError,
              'requestError',
              isA<TwoFactorTicketExpiredError>(),
            )
            .having((s) => s.needsRestart, 'needsRestart', isTrue),
      );
      expect(store.stored, isNull);
    });
  });
}
