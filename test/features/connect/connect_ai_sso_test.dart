import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_sign_in.dart';
import 'package:paperless_ai/core/instance/instance_type.dart';
import 'package:paperless_ai/core/instance/sso_browser.dart';
import 'package:paperless_ai/core/widgets/app_outlined_text_field.dart';
import 'package:paperless_ai/features/connect/presentation/connect_flow_controller.dart';

import '../../support/app_shell.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_sso_browser.dart';
import '../../support/test_app.dart';
import '../../support/test_container.dart';

const _redirectUri = 'io.github.xxroxxerxx.paperlessai:/oauth/callback';
const _label = 'Sign in with Keycloak';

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
  await tester.enterText(_field(label), FakeInstance.baseUrl);
  await tester.tap(find.text(next));
  await tester.pumpAndSettle();
}

void main() {
  late FakeInstance instance;
  late FakeSsoBrowser browser;
  late FakeCredentialStore store;

  setUp(() {
    instance = FakeInstance(version: '4.10.0')
      ..appSso = true
      ..ssoLabel = _label;
    browser = FakeSsoBrowser(instance.authorizeApp);
    store = FakeCredentialStore();
  });

  Future<void> pump(WidgetTester tester, {String locale = 'en'}) => pumpTestApp(
    tester,
    locale: Locale(locale),
    instance: instance,
    store: store,
    overrides: [ssoBrowserProvider.overrideWithValue(browser)],
  );

  group('sign-in step', () {
    testWidgets('signs in with the Instance\'s single sign-on', (tester) async {
      await pump(tester);
      await _enterUrl(tester);

      await _tapButton(tester, _label);

      expect(overviewScreen, findsOneWidget);
      expect(store.stored!.apiKey, startsWith('pai_app'));
      expect(store.stored!.instanceType, InstanceType.paperlessAi);
      final opened = browser.opened.single;
      expect(opened.path, '/api/auth/oidc/login');
      expect(opened.queryParameters, containsPair('app', '1'));
      expect(
        opened.queryParameters,
        containsPair('redirect_uri', _redirectUri),
      );
      expect(opened.queryParameters, containsPair('device_name', 'Pixel 8'));
      final exchange = instance.requests.lastWhere(
        (r) => r.uri.path == '/api/auth/token',
      );
      expect((exchange.data as Map)['deviceName'], 'Pixel 8');
      expect((exchange.data as Map).containsKey('password'), isFalse);
    });

    testWidgets('offers no single sign-on where apps may not use it', (
      tester,
    ) async {
      instance.appSso = false;
      await pump(tester);
      await _enterUrl(tester);

      expect(find.text(_label), findsNothing);
      expect(_field('Username'), findsOneWidget);
    });

    testWidgets('a closed browser says how an admin allows the app, and '
        'copies the address', (tester) async {
      browser.cancel = true;
      String? copied;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              copied = (call.arguments as Map)['text'] as String?;
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await pump(tester);
      await _enterUrl(tester);

      await _tapButton(tester, _label);

      expect(find.text('Could not sign in'), findsNothing);
      expect(
        find.text('Did the browser say this app may not sign in?'),
        findsOneWidget,
      );
      expect(find.textContaining(_redirectUri), findsOneWidget);
      await tester.tap(find.byTooltip('Copy address'));
      await tester.pumpAndSettle();
      expect(copied, _redirectUri);
      expect(find.text('Address copied'), findsOneWidget);
      expect(store.stored, isNull);
    });

    testWidgets('cancelling on the confirmation page just ends the attempt', (
      tester,
    ) async {
      browser.providerError = 'access_denied';
      await pump(tester);
      await _enterUrl(tester);

      await _tapButton(tester, _label);

      expect(find.text('Could not sign in'), findsNothing);
      expect(
        find.text('Did the browser say this app may not sign in?'),
        findsNothing,
      );
      expect(find.text(_label), findsOneWidget);
    });

    testWidgets('a refusal names its reason', (tester) async {
      browser
        ..providerError = 'access_denied'
        ..providerErrorDescription =
            'Your account is not in a group that may use Paperless-AI';
      await pump(tester);
      await _enterUrl(tester);

      await _tapButton(tester, _label);

      expect(find.text('Could not sign in'), findsOneWidget);
      expect(
        find.text(
          'The sign-in was refused: Your account is not in a group that may '
          'use Paperless-AI',
        ),
        findsOneWidget,
      );
    });

    testWidgets('an expired code asks to try again', (tester) async {
      browser = FakeSsoBrowser((_) => 'expired-code');
      await pump(tester);
      await _enterUrl(tester);

      await _tapButton(tester, _label);

      expect(
        find.text('The sign-in took too long or was already used. Try again.'),
        findsOneWidget,
      );
      expect(store.stored, isNull);
    });

    testWidgets('with password sign-in off, points to single sign-on too', (
      tester,
    ) async {
      instance.passwordLoginEnabled = false;
      await pump(tester);
      await _enterUrl(tester);
      await tester.enterText(_field('Username'), FakeInstance.validUsername);
      await tester.enterText(_field('Password'), FakeInstance.validPassword);
      await _tapButton(tester, 'Sign in');

      expect(
        find.text(
          'This Instance does not let anyone sign in with a password. Sign '
          'in with single sign-on or an API Key instead.',
        ),
        findsOneWidget,
      );
      await _tapButton(tester, _label);
      expect(overviewScreen, findsOneWidget);
    });

    testWidgets('is translated to German', (tester) async {
      instance.ssoLabel = null;
      browser.cancel = true;
      await pump(tester, locale: 'de');
      await _enterUrl(
        tester,
        connect: 'Mit einer Instanz verbinden',
        label: 'Adresse der Instanz',
        next: 'Weiter',
      );

      // The Instance's own label when the admin chose none.
      await _tapButton(tester, 'Sign in with SSO');

      expect(
        find.text(
          'Hat der Browser gemeldet, dass sich diese App nicht anmelden darf?',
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
        instance: instance,
        store: store,
        overrides: [ssoBrowserProvider.overrideWithValue(browser)],
      );
      container.listen(connectFlowControllerProvider, (_, _) {});
    });

    test('the step knows the offer and its label', () async {
      await flow().submitUrl(FakeInstance.baseUrl);

      expect(
        state(),
        isA<SignInStep>().having(
          (s) => s.appSso,
          'appSso',
          const AppSsoOffer(label: _label),
        ),
      );
    });

    test('the code is exchanged with the Proxy Headers', () async {
      await flow().submitUrl(
        FakeInstance.baseUrl,
        proxyHeaders: [('X-Proxy-Auth', 'proxy-secret')],
      );

      expect(await flow().submitAppSso(), isTrue);

      final exchange = instance.requests.lastWhere(
        (r) => r.uri.path == '/api/auth/token',
      );
      expect(exchange.headers['X-Proxy-Auth'], 'proxy-secret');
      expect(
        container.read(connectionControllerProvider).value,
        isA<Connected>(),
      );
    });

    // ADR 0009: the browser resolves a name on its own, outside the app's
    // local network check, so it never opens plain http by name.
    test('plain http by name does not open the browser', () async {
      await flow().submitUrl(
        'http://paperless.tail1234.ts.net',
        allowLocalHttp: true,
      );

      expect(await flow().submitAppSso(), isFalse);

      expect(
        state(),
        isA<SignInStep>().having(
          (s) => s.requestError,
          'requestError',
          isA<SsoNeedsHttpsError>(),
        ),
      );
      expect(browser.opened, isEmpty);
    });

    test('plain http by IP address opens the browser', () async {
      await flow().submitUrl('http://192.168.1.5:8000', allowLocalHttp: true);

      expect(await flow().submitAppSso(), isTrue);

      expect(
        browser.opened.single.toString(),
        startsWith('http://192.168.1.5:8000/'),
      );
    });

    test('a callback of another sign-in is refused', () async {
      browser.forgedState = 'someone-else';
      await flow().submitUrl(FakeInstance.baseUrl);

      expect(await flow().submitAppSso(), isFalse);

      expect(
        state(),
        isA<SignInStep>().having(
          (s) => s.requestError,
          'requestError',
          isA<SsoProviderError>().having(
            (e) => e.code,
            'code',
            'state_mismatch',
          ),
        ),
      );
      expect(
        instance.requests.where((r) => r.uri.path == '/api/auth/token'),
        isEmpty,
      );
    });

    test('an issued API Key that fails the check is revoked', () async {
      instance.issuedKeyScopes = const {'chat'};
      await flow().submitUrl(FakeInstance.baseUrl);

      expect(await flow().submitAppSso(), isFalse);

      final revoked = instance.requests.singleWhere(
        (r) => r.method == 'DELETE' && r.uri.path == '/api/auth/token',
      );
      expect(instance.keys, isNot(contains(revoked.headers['x-api-key'])));
      expect(store.stored, isNull);
    });

    test('is not offered by an Instance that does not let apps in', () async {
      instance.appSso = false;
      await flow().submitUrl(FakeInstance.baseUrl);

      expect((state() as SignInStep).appSso, isNull);
      expect(await flow().submitAppSso(), isFalse);
      expect(browser.opened, isEmpty);
    });

    test('a new attempt drops the note of the closed browser', () async {
      browser.cancel = true;
      await flow().submitUrl(FakeInstance.baseUrl);
      await flow().submitAppSso();
      expect((state() as SignInStep).appSsoHint, isTrue);

      browser.cancel = false;
      expect(await flow().submitAppSso(), isTrue);

      expect((state() as SignInStep).appSsoHint, isFalse);
    });
  });
}
