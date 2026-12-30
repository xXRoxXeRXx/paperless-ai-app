import 'dart:io';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/widgets/app_list_item.dart';
import 'package:paperless_ai/core/widgets/app_loading_indicator.dart';
import 'package:paperless_ai/core/widgets/app_outlined_text_field.dart';
import 'package:paperless_ai/core/widgets/app_tonal_icon.dart';

import '../../support/client_certificates.dart';
import '../../support/fake_client_certificate_picker.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';
import '../../support/app_shell.dart';

Finder _textFieldLabeled(String en, [String? de]) => find.byWidgetPredicate(
  (w) =>
      w is TextField &&
      (w.decoration?.labelText == en ||
          (de != null && w.decoration?.labelText == de)),
  description: 'TextField labeled "$en"',
);

final _urlField = _textFieldLabeled('Instance URL', 'Adresse der Instanz');
final _usernameField = _textFieldLabeled('Username', 'Benutzername');
final _passwordField = _textFieldLabeled('Password', 'Passwort');
final _twoFactorField = _textFieldLabeled(
  'Verification code',
  'Bestätigungscode',
);

AppIconTone _leadingTone(WidgetTester tester, Finder row) => tester
    .widget<AppTonalIcon>(
      find.descendant(of: row, matching: find.byType(AppTonalIcon)),
    )
    .tone;

Future<void> _openConnectFlow(WidgetTester tester) async {
  await tester.tap(find.text('Connect to an Instance'));
  await tester.pumpAndSettle();
}

Future<void> _enterUrl(WidgetTester tester, String url) async {
  await tester.enterText(_urlField, url);
  await tester.tap(find.text('Next'));
  await tester.pumpAndSettle();
}

Future<void> _signIn(
  WidgetTester tester, {
  String username = FakeInstance.validUsername,
  String password = FakeInstance.validPassword,
  String button = 'Sign in',
}) async {
  await tester.enterText(_usernameField, username);
  await tester.enterText(_passwordField, password);
  final submit = find.widgetWithText(FilledButton, button);
  await tester.ensureVisible(submit);
  await tester.pumpAndSettle();
  await tester.tap(submit);
  await tester.pumpAndSettle();
}

Future<void> _submitTwoFactor(
  WidgetTester tester, {
  String code = FakeInstance.validTwoFactorCode,
  String button = 'Verify',
}) async {
  await tester.enterText(_twoFactorField, code);
  final submit = find.widgetWithText(FilledButton, button);
  await tester.ensureVisible(submit);
  await tester.pumpAndSettle();
  await tester.tap(submit);
  await tester.pumpAndSettle();
}

String? _fieldFont(WidgetTester tester, Finder field) => tester
    .widget<EditableText>(
      find.descendant(of: field, matching: find.byType(EditableText)),
    )
    .style
    .fontFamily;

void _expectNoCards() => expect(find.byType(Card), findsNothing);

void main() {
  testWidgets('new user connects in two steps and lands on home', (
    tester,
  ) async {
    final instance = FakeInstance();
    final store = FakeCredentialStore();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: store,
      deviceName: 'Pixel 8',
    );

    await _openConnectFlow(tester);
    expect(find.text('Step 1 of 2'), findsOneWidget);
    await _enterUrl(tester, FakeInstance.baseUrl);
    expect(find.text('Step 2 of 2'), findsOneWidget);
    await _signIn(tester);

    expect(overviewScreen, findsOneWidget);
    expect(store.stored, isNotNull);
    expect(store.stored!.url, InstanceUrl.parse(FakeInstance.baseUrl));
    expect(store.stored!.apiKey, isNotEmpty);
    expect(store.stored!.apiKey, isNot(FakeInstance.validPassword));

    final tokenRequest = instance.requests.firstWhere(
      (r) => r.uri.path == '/api/auth/token',
    );
    expect(tokenRequest.data, {
      'username': FakeInstance.validUsername,
      'password': FakeInstance.validPassword,
      'deviceName': 'Pixel 8',
    });
    expect((tokenRequest.data as Map).containsKey('scopes'), isFalse);
  });

  testWidgets('a 2-step indicator names the steps and marks step 1 done', (
    tester,
  ) async {
    await pumpTestApp(tester, locale: const Locale('en'));

    await _openConnectFlow(tester);
    expect(find.text('Instance URL'), findsWidgets);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('API Key'), findsNothing);
    expect(find.text('Connection check'), findsNothing);
    expect(find.bySemanticsLabel('Instance URL, done'), findsNothing);

    await _enterUrl(tester, FakeInstance.baseUrl);
    expect(find.bySemanticsLabel('Instance URL, done'), findsOneWidget);
    expect(find.byKey(const Key('connect.apiKey')), findsNothing);
  });

  testWidgets('step names are translated to German', (tester) async {
    await pumpTestApp(tester, locale: const Locale('de'));

    await tester.tap(find.text('Mit einer Instanz verbinden'));
    await tester.pumpAndSettle();

    expect(find.text('Schritt 1 von 2'), findsOneWidget);
    expect(find.text('Adresse der Instanz'), findsWidgets);
    expect(find.text('Anmelden'), findsOneWidget);
  });

  testWidgets('Instance URL uses the standard font without autocorrect', (
    tester,
  ) async {
    await pumpTestApp(tester, locale: const Locale('en'));

    await _openConnectFlow(tester);
    expect(_fieldFont(tester, _urlField), isNot('Roboto Mono'));
    expect(tester.widget<TextField>(_urlField).autocorrect, isFalse);
  });

  testWidgets('sign-in step shows verified URL, supports autofill, hides '
      'password, and has no device name field', (tester) async {
    await pumpTestApp(tester, locale: const Locale('en'));

    await _openConnectFlow(tester);
    await _enterUrl(tester, FakeInstance.baseUrl);

    final urlRow = find.ancestor(
      of: find.text(InstanceUrl.parse(FakeInstance.baseUrl).toString()),
      matching: find.byType(AppListItem),
    );
    expect(urlRow, findsOneWidget);
    expect(tester.widget<AppListItem>(urlRow).monospaceSubtitle, isFalse);

    expect(find.byType(AutofillGroup), findsOneWidget);
    final usernameTextField = tester.widget<TextField>(_usernameField);
    final passwordTextField = tester.widget<TextField>(_passwordField);
    expect(usernameTextField.autofillHints, contains(AutofillHints.username));
    expect(passwordTextField.autofillHints, contains(AutofillHints.password));
    expect(passwordTextField.obscureText, isTrue);
    expect(find.byType(AppOutlinedTextField), findsNWidgets(2));
  });

  testWidgets('at a large text size the keyboard leaves the focused field, '
      'the next one and Sign in visible', (tester) async {
    const screen = Size(412, 915);
    const keyboard = 330.0;
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = screen;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpTestApp(tester, locale: const Locale('en'));
    await _openConnectFlow(tester);
    await _enterUrl(tester, FakeInstance.baseUrl);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await tester.pumpAndSettle();

    bool aboveKeyboard(Finder finder) {
      final rect = tester.getRect(finder);
      return rect.top >= 0 && rect.bottom <= screen.height - keyboard;
    }

    final signIn = find.widgetWithText(FilledButton, 'Sign in');
    await tester.showKeyboard(_usernameField);
    tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
    await tester.pumpAndSettle();
    expect(aboveKeyboard(_usernameField), isTrue);
    expect(aboveKeyboard(_passwordField), isTrue);

    await tester.showKeyboard(_passwordField);
    await tester.pumpAndSettle();
    expect(aboveKeyboard(_passwordField), isTrue);
    expect(aboveKeyboard(signIn), isTrue);
  });

  testWidgets('empty username and password are validated before sending', (
    tester,
  ) async {
    final instance = FakeInstance();
    await pumpTestApp(tester, locale: const Locale('en'), instance: instance);

    await _openConnectFlow(tester);
    await _enterUrl(tester, FakeInstance.baseUrl);
    final requestsAfterUrl = instance.requests.length;

    final submit = find.widgetWithText(FilledButton, 'Sign in');
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();

    expect(find.text('Enter your username first.'), findsOneWidget);
    expect(find.text('Enter your password first.'), findsOneWidget);
    expect(instance.requests, hasLength(requestsAfterUrl));
  });

  testWidgets('plain http is refused until local HTTP is allowed', (
    tester,
  ) async {
    final instance = FakeInstance();
    await pumpTestApp(tester, locale: const Locale('en'), instance: instance);

    await _openConnectFlow(tester);
    await _enterUrl(tester, 'http://fake.instance');

    expect(find.textContaining('turn on Allow local HTTP'), findsOneWidget);
    expect(find.text('Step 1 of 2'), findsOneWidget);
    expect(instance.requests, isEmpty);
  });

  group('Advanced sign-in options', () {
    final allowSwitch = find.widgetWithText(SwitchListTile, 'Allow local HTTP');

    testWidgets('are collapsed, with local HTTP off and explained', (
      tester,
    ) async {
      await pumpTestApp(tester, locale: const Locale('en'));
      await _openConnectFlow(tester);

      expect(find.text('Advanced sign-in options'), findsOneWidget);
      expect(allowSwitch, findsNothing);

      await tester.tap(find.text('Advanced sign-in options'));
      await tester.pumpAndSettle();

      expect(tester.widget<SwitchListTile>(allowSwitch).value, isFalse);
      expect(
        find.textContaining('home network or VPN, such as 192.168.x.x'),
        findsOneWidget,
      );
      expect(find.textContaining('sent in plain text'), findsOneWidget);
    });

    testWidgets('open by themselves when local http needs the switch, and '
        'connect once it is on', (tester) async {
      final instance = FakeInstance();
      final store = FakeCredentialStore();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: store,
      );
      await _openConnectFlow(tester);

      await _enterUrl(tester, 'http://192.168.1.5:8000');

      expect(find.textContaining('turn on Allow local HTTP'), findsOneWidget);
      expect(allowSwitch, findsOneWidget);
      expect(instance.requests, isEmpty);

      await tester.tap(allowSwitch);
      await tester.pumpAndSettle();
      expect(find.textContaining('turn on Allow local HTTP'), findsNothing);
      expect(tester.widget<SwitchListTile>(allowSwitch).value, isTrue);

      await tester.ensureVisible(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Step 2 of 2'), findsOneWidget);
      await _signIn(tester);

      expect(store.stored!.url.toString(), 'http://192.168.1.5:8000');
      expect(store.stored!.url.isPlainHttp, isTrue);
    });

    testWidgets('open by themselves when a proxy redirects, and connect '
        'once its Proxy Header is added', (tester) async {
      final instance = FakeInstance()
        ..proxyHeader = ('X-Proxy-Auth', 'Basic YWxpY2U6c2VjcmV0');
      final store = FakeCredentialStore();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: store,
      );
      await _openConnectFlow(tester);

      await _enterUrl(tester, FakeInstance.baseUrl);
      expect(find.textContaining('This address redirects'), findsOneWidget);
      expect(find.text('Proxy headers'), findsOneWidget);
      expect(
        find.textContaining('Authelia or Cloudflare Access'),
        findsOneWidget,
      );

      final add = find.text('Add header');
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.enterText(_textFieldLabeled('Header name'), 'X-Proxy-Auth');
      await tester.enterText(
        _textFieldLabeled('Value'),
        'Basic YWxpY2U6c2VjcmV0',
      );
      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: _textFieldLabeled('Value'),
                matching: find.byType(EditableText),
              ),
            )
            .obscureText,
        isTrue,
      );
      expect(find.textContaining('This address redirects'), findsNothing);

      await tester.ensureVisible(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Step 2 of 2'), findsOneWidget);
      await _signIn(tester);

      expect(store.stored!.proxyHeaders.headers, {
        'X-Proxy-Auth': 'Basic YWxpY2U6c2VjcmV0',
      });
    });

    testWidgets('explain a Proxy Header that cannot be sent, and drop it '
        'when removed', (tester) async {
      final instance = FakeInstance();
      await pumpTestApp(tester, locale: const Locale('en'), instance: instance);
      await _openConnectFlow(tester);
      await tester.tap(find.text('Advanced sign-in options'));
      await tester.pumpAndSettle();
      final add = find.text('Add header');
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.enterText(_textFieldLabeled('Header name'), 'Authorization');
      await tester.enterText(_textFieldLabeled('Value'), 'Basic abc');
      await tester.enterText(_urlField, FakeInstance.baseUrl);
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();

      expect(
        find.textContaining('The app sets “Authorization” itself.'),
        findsOneWidget,
      );
      expect(instance.requests, isEmpty);

      await tester.tap(find.byTooltip('Remove header'));
      await tester.pumpAndSettle();
      expect(_textFieldLabeled('Header name'), findsNothing);
      expect(find.textContaining('itself.'), findsNothing);
    });

    testWidgets('are translated to German', (tester) async {
      await pumpTestApp(tester, locale: const Locale('de'));
      await tester.tap(find.text('Mit einer Instanz verbinden'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Erweiterte Anmeldeoptionen'));
      await tester.pumpAndSettle();

      expect(find.text('Lokales HTTP erlauben'), findsOneWidget);
      expect(find.textContaining('im Klartext übertragen'), findsOneWidget);
    });
  });

  testWidgets('an invalid URL is explained', (tester) async {
    await pumpTestApp(tester, locale: const Locale('en'));

    await _openConnectFlow(tester);
    await _enterUrl(tester, 'not a url');

    expect(find.text('This is not a valid address.'), findsOneWidget);
  });

  final urlStepOutcomes = <String, (void Function(FakeInstance), String)>{
    'unreachable host': (
      (f) => f.networkFailure = FakeNetworkFailure.unreachable,
      'The Instance cannot be reached',
    ),
    'certificate error': (
      (f) => f.networkFailure = FakeNetworkFailure.certificate,
      'certificate',
    ),
    'timeout': (
      (f) => f.networkFailure = FakeNetworkFailure.timeout,
      'did not answer in time',
    ),
    'internal error': (
      (f) => f.serverErrorStatus = 500,
      'The Instance reported an internal error (500).',
    ),
    'Instance too old': ((f) => f.version = '4.7.0', 'Paperless-AI 4.7.0'),
    'not Paperless-AI': (
      (f) => f.notPaperlessAi = true,
      'does not look like Paperless-AI',
    ),
    'not set up': ((f) => f.setupRequired = true, 'not finished its setup'),
  };

  urlStepOutcomes.forEach((name, spec) {
    final (configure, message) = spec;
    testWidgets('URL step stays on step 1 and shows a message for $name', (
      tester,
    ) async {
      final instance = FakeInstance();
      configure(instance);
      final store = FakeCredentialStore();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: store,
      );

      await _openConnectFlow(tester);
      await _enterUrl(tester, FakeInstance.baseUrl);

      expect(find.text('Step 1 of 2'), findsOneWidget);
      expect(_usernameField, findsNothing);
      final failure = find.widgetWithText(AppListItem, 'Could not connect');
      expect(failure, findsOneWidget);
      expect(_leadingTone(tester, failure), AppIconTone.error);
      expect(find.textContaining(message), findsOneWidget);
      // Only a not-Paperless-AI answer goes on to ask whether it is
      // Paperless-ngx; nothing is sent with credentials.
      expect(instance.requests.first.uri.path, '/api/session');
      expect(instance.requests.length, lessThanOrEqualTo(2));
      for (final request in instance.requests) {
        expect(request.headers.containsKey('x-api-key'), isFalse);
        expect(request.headers.containsKey('authorization'), isFalse);
      }
      expect(store.stored, isNull);
    });
  });

  testWidgets('the connection error goes as soon as the URL is edited', (
    tester,
  ) async {
    final instance = FakeInstance()..notPaperlessAi = true;
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: FakeCredentialStore(),
    );
    await _openConnectFlow(tester);
    await _enterUrl(tester, 'https://example.invalid');
    expect(find.text('Could not connect'), findsOneWidget);

    await tester.enterText(_urlField, FakeInstance.baseUrl);
    await tester.pumpAndSettle();

    expect(find.text('Could not connect'), findsNothing);
    expect(find.text('Step 1 of 2'), findsOneWidget);
  });

  testWidgets('an invalid URL message goes as soon as the URL is edited', (
    tester,
  ) async {
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: FakeInstance(),
      store: FakeCredentialStore(),
    );
    await _openConnectFlow(tester);
    await _enterUrl(tester, 'http://fake.instance');
    final field = tester.widget<TextField>(_urlField);
    expect(field.decoration?.errorText, isNotNull);

    await tester.enterText(_urlField, 'https://fake.instance');
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(_urlField).decoration?.errorText, isNull);
  });

  testWidgets(
    'URL step advances after retrying a previously failing Instance',
    (tester) async {
      final instance = FakeInstance()
        ..networkFailure = FakeNetworkFailure.unreachable;
      await pumpTestApp(tester, locale: const Locale('en'), instance: instance);

      await _openConnectFlow(tester);
      await _enterUrl(tester, FakeInstance.baseUrl);
      expect(find.text('Step 1 of 2'), findsOneWidget);
      expect(find.text('Could not connect'), findsOneWidget);

      instance.networkFailure = null;
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      expect(find.text('Step 2 of 2'), findsOneWidget);
    },
  );

  final signInOutcomes =
      <String, (void Function(FakeInstance), String, String)>{
        'invalid credentials': (
          (_) {},
          'wrong-password',
          'The username or password is incorrect.',
        ),
        'rate limited with retry timing': (
          (f) => f
            ..signInRateLimited = true
            ..signInRetryAfterSeconds = 42,
          FakeInstance.validPassword,
          'Try again in 42 seconds.',
        ),
        'rate limited without retry timing': (
          (f) => f.signInRateLimited = true,
          FakeInstance.validPassword,
          'Try again shortly.',
        ),
        'issued key missing read permission': (
          (f) => f.issuedKeyScopes = const {'chat'},
          FakeInstance.validPassword,
          'not allowed to read documents',
        ),
      };

  signInOutcomes.forEach((name, spec) {
    final (configure, password, message) = spec;
    testWidgets('sign-in step shows a message for $name', (tester) async {
      final instance = FakeInstance();
      configure(instance);
      final store = FakeCredentialStore();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: store,
      );

      await _openConnectFlow(tester);
      await _enterUrl(tester, FakeInstance.baseUrl);
      await _signIn(tester, password: password);

      expect(find.text('Step 2 of 2'), findsOneWidget);
      final failure = find.widgetWithText(AppListItem, 'Could not sign in');
      expect(failure, findsOneWidget);
      expect(_leadingTone(tester, failure), AppIconTone.error);
      expect(find.textContaining(message), findsOneWidget);
      expect(store.stored, isNull);
    });
  });

  testWidgets('sign-in error messages are translated to German', (
    tester,
  ) async {
    final instance = FakeInstance();
    await pumpTestApp(tester, locale: const Locale('de'), instance: instance);

    await tester.tap(find.text('Mit einer Instanz verbinden'));
    await tester.pumpAndSettle();
    await tester.enterText(_urlField, FakeInstance.baseUrl);
    await tester.tap(find.text('Weiter'));
    await tester.pumpAndSettle();
    await _signIn(tester, password: 'wrong', button: 'Anmelden');

    expect(find.text('Anmeldung fehlgeschlagen'), findsOneWidget);
    expect(find.text('Benutzername oder Passwort ist falsch.'), findsOneWidget);

    instance
      ..signInRateLimited = true
      ..signInRetryAfterSeconds = 42;
    await _signIn(tester, button: 'Anmelden');
    expect(find.textContaining('in 42 Sekunden'), findsOneWidget);
  });

  group('Client Certificate', () {
    Future<void> openAdvancedOptions(WidgetTester tester, String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    Future<void> tapVisible(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    testWidgets('is picked, opened with its password, shown with subject '
        'and expiry, and kept with the Account', (tester) async {
      final certificate = (await tester.runAsync(testClientCertificate))!;
      final store = FakeCredentialStore();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        store: store,
        overrides: clientCertificateOverrides(certificate),
      );
      await _openConnectFlow(tester);
      await openAdvancedOptions(tester, 'Advanced sign-in options');

      expect(find.text('Client certificate'), findsOneWidget);
      expect(find.textContaining('mutual TLS'), findsOneWidget);
      await tapVisible(tester, find.text('Choose certificate file'));

      final password = _textFieldLabeled('Certificate password');
      expect(password, findsOneWidget);
      expect(find.text('device.p12'), findsOneWidget);
      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: password,
                matching: find.byType(EditableText),
              ),
            )
            .obscureText,
        isTrue,
      );

      await tester.enterText(password, 'wrong');
      await tapVisible(tester, find.text('Use certificate'));
      expect(
        find.text('The password does not open this certificate file.'),
        findsOneWidget,
      );

      await tester.enterText(password, testCertificatePassword);
      await tapVisible(tester, find.text('Use certificate'));
      expect(find.text(testCertificateSubject), findsOneWidget);
      expect(find.textContaining('Valid until'), findsOneWidget);
      expect(find.textContaining('does not open'), findsNothing);
      expect(_textFieldLabeled('Certificate password'), findsNothing);

      await tester.enterText(_urlField, FakeInstance.baseUrl);
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      expect(find.text('Step 2 of 2'), findsOneWidget);
      await _signIn(tester);

      expect(store.stored!.clientCertificate, same(certificate));
    });

    testWidgets('a picked file is checked on Next, and can be removed', (
      tester,
    ) async {
      final certificate = (await tester.runAsync(testClientCertificate))!;
      final instance = FakeInstance();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        overrides: clientCertificateOverrides(certificate),
      );
      await _openConnectFlow(tester);
      await openAdvancedOptions(tester, 'Advanced sign-in options');
      await tapVisible(tester, find.text('Choose certificate file'));

      await tester.enterText(_urlField, FakeInstance.baseUrl);
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      expect(
        find.text('The password does not open this certificate file.'),
        findsOneWidget,
      );
      expect(instance.requests, isEmpty);

      await tapVisible(tester, find.byTooltip('Remove certificate'));
      expect(_textFieldLabeled('Certificate password'), findsNothing);
      expect(find.textContaining('does not open'), findsNothing);
      expect(find.text('Choose certificate file'), findsOneWidget);
    });

    testWidgets('a server asking for one says so and opens the advanced '
        'options', (tester) async {
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        httpAdapter: _TlsAlertAdapter(),
      );
      await _openConnectFlow(tester);

      await _enterUrl(tester, FakeInstance.baseUrl);

      expect(
        find.textContaining('The server asks for a client certificate'),
        findsOneWidget,
      );
      expect(find.text('Choose certificate file'), findsOneWidget);
    });

    testWidgets('is translated to German', (tester) async {
      final certificate = (await tester.runAsync(testClientCertificate))!;
      await pumpTestApp(
        tester,
        locale: const Locale('de'),
        overrides: clientCertificateOverrides(certificate),
      );
      await tester.tap(find.text('Mit einer Instanz verbinden'));
      await tester.pumpAndSettle();
      await openAdvancedOptions(tester, 'Erweiterte Anmeldeoptionen');

      expect(find.text('Client-Zertifikat'), findsOneWidget);
      await tapVisible(tester, find.text('Zertifikatsdatei wählen'));
      final password = _textFieldLabeled('Zertifikatspasswort');
      await tester.enterText(password, 'falsch');
      await tapVisible(tester, find.text('Zertifikat verwenden'));
      expect(
        find.text('Das Passwort öffnet diese Zertifikatsdatei nicht.'),
        findsOneWidget,
      );

      await tester.enterText(password, testCertificatePassword);
      await tapVisible(tester, find.text('Zertifikat verwenden'));
      expect(find.text(testCertificateSubject), findsOneWidget);
      expect(find.textContaining('Gültig bis'), findsOneWidget);
      expect(find.byTooltip('Zertifikat entfernen'), findsOneWidget);
    });
  });

  group('pasted API Key', () {
    final apiKeyField = _textFieldLabeled('API Key', 'API-Schlüssel');

    Future<void> submitKey(
      WidgetTester tester,
      String key, {
      String button = 'Sign in',
    }) async {
      await tester.enterText(apiKeyField, key);
      final submit = find.widgetWithText(FilledButton, button);
      await tester.ensureVisible(submit);
      await tester.pumpAndSettle();
      await tester.tap(submit);
      await tester.pumpAndSettle();
    }

    testWidgets('connects a Paperless-AI Instance without a password', (
      tester,
    ) async {
      final store = FakeCredentialStore();
      await pumpTestApp(tester, locale: const Locale('en'), store: store);

      await _openConnectFlow(tester);
      await _enterUrl(tester, FakeInstance.baseUrl);
      final useKey = find.text('Sign in with an API Key instead');
      await tester.ensureVisible(useKey);
      await tester.tap(useKey);
      await tester.pumpAndSettle();

      expect(_usernameField, findsNothing);
      expect(
        find.text(
          'Create one in Paperless-AI under Settings, API keys. It is '
          'stored securely on this device.',
        ),
        findsOneWidget,
      );

      await submitKey(tester, '');
      expect(find.text('Enter the API Key first.'), findsOneWidget);

      await submitKey(tester, 'pai_wrong_key');
      expect(
        find.text(
          'This API Key is not valid. Check it in Paperless-AI under '
          'Settings, API keys.',
        ),
        findsOneWidget,
      );
      expect(store.stored, isNull);

      await submitKey(tester, FakeInstance.validKey);
      expect(overviewScreen, findsOneWidget);
      expect(store.stored!.apiKey, FakeInstance.validKey);
    });

    testWidgets('is offered in place of the password when the Instance has '
        'password sign-in turned off', (tester) async {
      final instance = FakeInstance()..passwordLoginEnabled = false;
      final store = FakeCredentialStore();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: store,
      );

      await _openConnectFlow(tester);
      await _enterUrl(tester, FakeInstance.baseUrl);
      await _signIn(tester);

      expect(find.text('Could not sign in'), findsNothing);
      expect(find.text('Password sign-in is turned off'), findsOneWidget);
      expect(_usernameField, findsNothing);
      expect(_passwordField, findsNothing);
      expect(apiKeyField, findsOneWidget);
      expect(
        find.text('Sign in with username and password instead'),
        findsNothing,
      );

      await submitKey(tester, FakeInstance.validKey);
      expect(overviewScreen, findsOneWidget);
      expect(store.stored!.apiKey, FakeInstance.validKey);
    });

    testWidgets('is explained in German', (tester) async {
      final instance = FakeInstance()..passwordLoginEnabled = false;
      await pumpTestApp(tester, locale: const Locale('de'), instance: instance);

      await tester.tap(find.text('Mit einer Instanz verbinden'));
      await tester.pumpAndSettle();
      await tester.enterText(_urlField, FakeInstance.baseUrl);
      await tester.tap(find.text('Weiter'));
      await tester.pumpAndSettle();
      await _signIn(tester, button: 'Anmelden');

      expect(
        find.text('Anmeldung mit Passwort ist ausgeschaltet'),
        findsOneWidget,
      );
      await submitKey(tester, 'pai_wrong_key', button: 'Anmelden');
      expect(
        find.text(
          'Dieser API-Schlüssel ist ungültig. Prüfe ihn in Paperless-AI '
          'unter Einstellungen, API-Schlüssel.',
        ),
        findsOneWidget,
      );
    });
  });

  testWidgets('a failure in the app during sign-in is explained and the '
      'user can try again', (tester) async {
    final store = FakeCredentialStore()
      ..writeError = PlatformException(code: 'storage');
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: FakeInstance(),
      store: store,
    );

    await _openConnectFlow(tester);
    await _enterUrl(tester, FakeInstance.baseUrl);
    await _signIn(tester);

    final failure = find.widgetWithText(AppListItem, 'Could not sign in');
    expect(failure, findsOneWidget);
    expect(
      find.text('Something went wrong in the app. Try again.'),
      findsOneWidget,
    );
    expect(find.byType(AppLoadingIndicator), findsNothing);

    store.writeError = null;
    await _signIn(tester);
    expect(store.stored, isNotNull);
  });

  testWidgets('user can fix credentials after a failed sign-in', (
    tester,
  ) async {
    final instance = FakeInstance();
    await pumpTestApp(tester, locale: const Locale('en'), instance: instance);

    await _openConnectFlow(tester);
    await _enterUrl(tester, FakeInstance.baseUrl);
    await _signIn(tester, password: 'wrong-password');
    expect(find.text('The username or password is incorrect.'), findsOneWidget);

    await _signIn(tester, password: FakeInstance.validPassword);
    expect(overviewScreen, findsOneWidget);
  });

  testWidgets('user can go back to step 1 from sign-in step', (tester) async {
    await pumpTestApp(tester, locale: const Locale('en'));

    await _openConnectFlow(tester);
    await _enterUrl(tester, FakeInstance.baseUrl);
    expect(find.text('Step 2 of 2'), findsOneWidget);

    final back = find.text('Back');
    await tester.ensureVisible(back);
    await tester.pumpAndSettle();
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(find.text('Step 1 of 2'), findsOneWidget);
  });

  testWidgets('going back to step 1 clears the password', (tester) async {
    await pumpTestApp(tester, locale: const Locale('en'));

    await _openConnectFlow(tester);
    await _enterUrl(tester, FakeInstance.baseUrl);
    await tester.enterText(_passwordField, FakeInstance.validPassword);

    final back = find.text('Back');
    await tester.ensureVisible(back);
    await tester.pumpAndSettle();
    await tester.tap(back);
    await tester.pumpAndSettle();

    await _enterUrl(tester, FakeInstance.baseUrl);
    expect(_passwordField, findsOneWidget);
    expect(tester.widget<TextField>(_passwordField).controller!.text, isEmpty);
  });

  testWidgets('every step is native Material 3: outlined text fields, '
      'no cards, frames or pills', (tester) async {
    await pumpTestApp(tester, locale: const Locale('en'));

    await _openConnectFlow(tester);
    _expectNoCards();
    expect(
      find.ancestor(of: _urlField, matching: find.byType(AppOutlinedTextField)),
      findsOneWidget,
    );

    await _enterUrl(tester, FakeInstance.baseUrl);
    _expectNoCards();
    expect(
      find.ancestor(
        of: _usernameField,
        matching: find.byType(AppOutlinedTextField),
      ),
      findsOneWidget,
    );
    expect(
      find.ancestor(
        of: _passwordField,
        matching: find.byType(AppOutlinedTextField),
      ),
      findsOneWidget,
    );
  });

  group('app start', () {
    final stored = Credentials(
      url: InstanceUrl.parse(FakeInstance.baseUrl),
      apiKey: FakeInstance.validKey,
    );

    testWidgets('app with stored credentials opens on home', (tester) async {
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        store: FakeCredentialStore(stored),
      );

      expect(overviewScreen, findsOneWidget);
    });

    testWidgets('app without credentials opens on the start screen', (
      tester,
    ) async {
      await pumpTestApp(tester, locale: const Locale('en'));

      expect(find.text('Connect to an Instance'), findsOneWidget);
    });
  });

  group('inline 2FA', () {
    testWidgets(
      '2FA challenge switches Step 2 inline to code verification, keeps '
      'verified URL visible, and connects on valid code',
      (tester) async {
        final instance = FakeInstance()..twoFactorRequired = true;
        final store = FakeCredentialStore();
        await pumpTestApp(
          tester,
          locale: const Locale('en'),
          instance: instance,
          store: store,
        );

        await _openConnectFlow(tester);
        await _enterUrl(tester, FakeInstance.baseUrl);
        await _signIn(tester);

        expect(find.text('Step 2 of 2'), findsOneWidget);
        expect(find.text('Two-factor authentication'), findsOneWidget);
        final urlRow = find.ancestor(
          of: find.text(InstanceUrl.parse(FakeInstance.baseUrl).toString()),
          matching: find.byType(AppListItem),
        );
        expect(urlRow, findsOneWidget);
        expect(tester.widget<AppListItem>(urlRow).monospaceSubtitle, isFalse);
        expect(_usernameField, findsNothing);
        expect(_passwordField, findsNothing);
        expect(_twoFactorField, findsOneWidget);
        expect(_fieldFont(tester, _twoFactorField), isNot('Roboto Mono'));
        expect(
          tester.widget<TextField>(_twoFactorField).autofillHints,
          contains(AutofillHints.oneTimeCode),
        );
        _expectNoCards();
        expect(store.stored, isNull);

        await _submitTwoFactor(tester);

        expect(overviewScreen, findsOneWidget);
        expect(store.stored, isNotNull);
        expect(store.stored!.url, InstanceUrl.parse(FakeInstance.baseUrl));
        expect(store.stored!.apiKey, isNotEmpty);
        expect(store.stored!.apiKey, isNot(FakeInstance.validPassword));
        expect(store.stored!.apiKey, isNot(FakeInstance.validTwoFactorCode));

        final verifyRequest = instance.requests.lastWhere(
          (r) => r.uri.path == '/api/auth/token',
        );
        final payload = verifyRequest.data as Map;
        expect(payload['ticket'], isA<String>());
        expect((payload['ticket'] as String), isNotEmpty);
        expect(payload['code'], FakeInstance.validTwoFactorCode);
        expect(store.stored!.apiKey, isNot(payload['ticket']));
      },
    );

    testWidgets('empty 2FA code is validated before sending', (tester) async {
      final instance = FakeInstance()..twoFactorRequired = true;
      await pumpTestApp(tester, locale: const Locale('en'), instance: instance);

      await _openConnectFlow(tester);
      await _enterUrl(tester, FakeInstance.baseUrl);
      await _signIn(tester);
      final requestsBefore = instance.requests.length;

      final verify = find.widgetWithText(FilledButton, 'Verify');
      await tester.ensureVisible(verify);
      await tester.pumpAndSettle();
      await tester.tap(verify);
      await tester.pumpAndSettle();

      expect(find.text('Enter your verification code first.'), findsOneWidget);
      expect(instance.requests, hasLength(requestsBefore));
    });

    testWidgets(
      'invalid 2FA code keeps user on 2FA prompt and allows retrying to succeed',
      (tester) async {
        final instance = FakeInstance()..twoFactorRequired = true;
        final store = FakeCredentialStore();
        await pumpTestApp(
          tester,
          locale: const Locale('en'),
          instance: instance,
          store: store,
        );

        await _openConnectFlow(tester);
        await _enterUrl(tester, FakeInstance.baseUrl);
        await _signIn(tester);

        await _submitTwoFactor(tester, code: '000000');

        expect(find.text('Step 2 of 2'), findsOneWidget);
        expect(_twoFactorField, findsOneWidget);
        final failure = find.widgetWithText(
          AppListItem,
          'Could not verify code',
        );
        expect(failure, findsOneWidget);
        expect(
          tester
              .widget<AppTonalIcon>(
                find.descendant(
                  of: failure,
                  matching: find.byType(AppTonalIcon),
                ),
              )
              .tone,
          AppIconTone.error,
        );
        expect(
          find.textContaining('verification code is not valid'),
          findsOneWidget,
        );
        expect(store.stored, isNull);

        await _submitTwoFactor(tester, code: FakeInstance.validTwoFactorCode);

        expect(overviewScreen, findsOneWidget);
        expect(store.stored, isNotNull);
      },
    );

    testWidgets(
      'expired 2FA ticket shows error and lets user return to credentials to restart sign-in',
      (tester) async {
        final instance = FakeInstance()..twoFactorRequired = true;
        final store = FakeCredentialStore();
        await pumpTestApp(
          tester,
          locale: const Locale('en'),
          instance: instance,
          store: store,
        );

        await _openConnectFlow(tester);
        await _enterUrl(tester, FakeInstance.baseUrl);
        await _signIn(tester);

        instance.twoFactorTicketExpired = true;
        await _submitTwoFactor(tester);

        final failure = find.widgetWithText(
          AppListItem,
          'Could not verify code',
        );
        expect(failure, findsOneWidget);
        expect(
          tester
              .widget<AppTonalIcon>(
                find.descendant(
                  of: failure,
                  matching: find.byType(AppTonalIcon),
                ),
              )
              .tone,
          AppIconTone.error,
        );
        expect(find.textContaining('session has expired'), findsOneWidget);
        expect(store.stored, isNull);

        final restart = find.widgetWithText(FilledButton, 'Sign in again');
        await tester.ensureVisible(restart);
        await tester.pumpAndSettle();
        await tester.tap(restart);
        await tester.pumpAndSettle();

        expect(_usernameField, findsOneWidget);
        expect(_passwordField, findsOneWidget);

        instance.twoFactorTicketExpired = false;
        await _signIn(tester);
        await _submitTwoFactor(tester);
        expect(overviewScreen, findsOneWidget);
      },
    );

    testWidgets(
      '2FA lockout shows error and allows returning to credentials or URL',
      (tester) async {
        final instance = FakeInstance()
          ..twoFactorRequired = true
          ..twoFactorMaxAttempts = 1;
        final store = FakeCredentialStore();
        await pumpTestApp(
          tester,
          locale: const Locale('en'),
          instance: instance,
          store: store,
        );

        await _openConnectFlow(tester);
        await _enterUrl(tester, FakeInstance.baseUrl);
        await _signIn(tester);

        await _submitTwoFactor(tester, code: '000000');

        final failure = find.widgetWithText(
          AppListItem,
          'Could not verify code',
        );
        expect(failure, findsOneWidget);
        expect(
          tester
              .widget<AppTonalIcon>(
                find.descendant(
                  of: failure,
                  matching: find.byType(AppTonalIcon),
                ),
              )
              .tone,
          AppIconTone.error,
        );
        expect(
          find.textContaining('Too many failed verification attempts'),
          findsOneWidget,
        );
        expect(store.stored, isNull);

        final changeUrl = find.text('Change Instance URL');
        await tester.ensureVisible(changeUrl);
        await tester.pumpAndSettle();
        await tester.tap(changeUrl);
        await tester.pumpAndSettle();

        expect(find.text('Step 1 of 2'), findsOneWidget);
        expect(_urlField, findsOneWidget);
      },
    );

    testWidgets(
      'rate limiting during 2FA shows retry delay and allows returning to credentials',
      (tester) async {
        final instance = FakeInstance()..twoFactorRequired = true;
        final store = FakeCredentialStore();
        await pumpTestApp(
          tester,
          locale: const Locale('en'),
          instance: instance,
          store: store,
        );

        await _openConnectFlow(tester);
        await _enterUrl(tester, FakeInstance.baseUrl);
        await _signIn(tester);

        instance
          ..signInRateLimited = true
          ..signInRetryAfterSeconds = 25;
        await _submitTwoFactor(tester);

        expect(find.text('Could not verify code'), findsOneWidget);
        expect(find.textContaining('Try again in 25 seconds.'), findsOneWidget);
        expect(store.stored, isNull);

        final back = find.text('Back');
        await tester.ensureVisible(back);
        await tester.pumpAndSettle();
        await tester.tap(back);
        await tester.pumpAndSettle();

        expect(_usernameField, findsOneWidget);
        expect(_passwordField, findsOneWidget);
      },
    );

    testWidgets(
      'user can go back to edit credentials or URL directly from 2FA view',
      (tester) async {
        final instance = FakeInstance()..twoFactorRequired = true;
        await pumpTestApp(
          tester,
          locale: const Locale('en'),
          instance: instance,
        );

        await _openConnectFlow(tester);
        await _enterUrl(tester, FakeInstance.baseUrl);
        await _signIn(tester);
        expect(_twoFactorField, findsOneWidget);

        final back = find.text('Back');
        await tester.ensureVisible(back);
        await tester.pumpAndSettle();
        await tester.tap(back);
        await tester.pumpAndSettle();
        expect(_usernameField, findsOneWidget);

        await _signIn(tester);
        expect(_twoFactorField, findsOneWidget);

        final changeUrl = find.text('Change Instance URL');
        await tester.ensureVisible(changeUrl);
        await tester.pumpAndSettle();
        await tester.tap(changeUrl);
        await tester.pumpAndSettle();
        expect(find.text('Step 1 of 2'), findsOneWidget);
      },
    );

    testWidgets('2FA prompt and error messages are translated to German', (
      tester,
    ) async {
      final instance = FakeInstance()..twoFactorRequired = true;
      await pumpTestApp(tester, locale: const Locale('de'), instance: instance);

      await tester.tap(find.text('Mit einer Instanz verbinden'));
      await tester.pumpAndSettle();
      await tester.enterText(_urlField, FakeInstance.baseUrl);
      await tester.tap(find.text('Weiter'));
      await tester.pumpAndSettle();
      await _signIn(tester, button: 'Anmelden');

      expect(find.text('Zwei-Faktor-Authentifizierung'), findsOneWidget);
      expect(find.text('Bestätigungscode'), findsOneWidget);

      final verify = find.widgetWithText(FilledButton, 'Bestätigen');
      await tester.ensureVisible(verify);
      await tester.pumpAndSettle();
      await tester.tap(verify);
      await tester.pumpAndSettle();
      expect(
        find.text('Gib zuerst deinen Bestätigungscode ein.'),
        findsOneWidget,
      );

      await _submitTwoFactor(tester, code: '000000', button: 'Bestätigen');
      expect(find.text('Bestätigung fehlgeschlagen'), findsOneWidget);
      expect(
        find.text(
          'Dieser Bestätigungscode ist ungültig. Prüfe den Code und versuche es erneut.',
        ),
        findsOneWidget,
      );

      instance.twoFactorTicketExpired = true;
      await _submitTwoFactor(tester, button: 'Bestätigen');
      expect(
        find.text(
          'Deine Zwei-Faktor-Anmeldung ist abgelaufen. Melde dich erneut an.',
        ),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(FilledButton, 'Erneut anmelden'),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Erneut anmelden'));
      await tester.pumpAndSettle();
      instance
        ..twoFactorTicketExpired = false
        ..twoFactorLocked = true;
      await _signIn(tester, button: 'Anmelden');
      await _submitTwoFactor(tester, button: 'Bestätigen');
      expect(
        find.text(
          'Zu viele fehlgeschlagene Bestätigungsversuche. Melde dich später erneut an.',
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      'entering 2FA clears the password so returning to credentials does not retain it',
      (tester) async {
        final instance = FakeInstance()..twoFactorRequired = true;
        await pumpTestApp(
          tester,
          locale: const Locale('en'),
          instance: instance,
        );

        await _openConnectFlow(tester);
        await _enterUrl(tester, FakeInstance.baseUrl);
        await _signIn(tester);
        expect(_twoFactorField, findsOneWidget);

        final back = find.text('Back');
        await tester.ensureVisible(back);
        await tester.pumpAndSettle();
        await tester.tap(back);
        await tester.pumpAndSettle();

        expect(_passwordField, findsOneWidget);
        expect(
          tester.widget<TextField>(_passwordField).controller!.text,
          isEmpty,
        );
      },
    );

    testWidgets(
      'a wrong code stays in the field, leaving the prompt clears it',
      (tester) async {
        final instance = FakeInstance()..twoFactorRequired = true;
        await pumpTestApp(
          tester,
          locale: const Locale('en'),
          instance: instance,
        );

        await _openConnectFlow(tester);
        await _enterUrl(tester, FakeInstance.baseUrl);
        await _signIn(tester);
        await _submitTwoFactor(tester, code: '000000');

        expect(
          tester.widget<TextField>(_twoFactorField).controller!.text,
          '000000',
        );

        final back = find.text('Back');
        await tester.ensureVisible(back);
        await tester.pumpAndSettle();
        await tester.tap(back);
        await tester.pumpAndSettle();
        await _signIn(tester);

        expect(
          tester.widget<TextField>(_twoFactorField).controller!.text,
          isEmpty,
        );
      },
    );
  });

  testWidgets('an empty password keeps the last sign-in error visible', (
    tester,
  ) async {
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: FakeInstance(),
    );

    await _openConnectFlow(tester);
    await _enterUrl(tester, FakeInstance.baseUrl);
    await _signIn(tester, password: 'wrong');
    expect(find.text('Could not sign in'), findsOneWidget);

    await _signIn(tester, password: '');

    expect(find.text('Could not sign in'), findsOneWidget);
    expect(find.text('Enter your password first.'), findsOneWidget);
  });

  testWidgets('password field eye icon toggles password visibility while '
      'keeping autocorrect and personalised learning off', (tester) async {
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: FakeInstance(),
    );

    await _openConnectFlow(tester);
    await _enterUrl(tester, FakeInstance.baseUrl);

    TextField passwordField() => tester.widget<TextField>(_passwordField);

    expect(passwordField().obscureText, isTrue);
    expect(passwordField().autocorrect, isFalse);
    expect(passwordField().enableSuggestions, isFalse);
    expect(passwordField().enableIMEPersonalizedLearning, isFalse);
    expect(find.byTooltip('Show password'), findsOneWidget);

    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();

    expect(passwordField().obscureText, isFalse);
    expect(passwordField().autocorrect, isFalse);
    expect(passwordField().enableSuggestions, isFalse);
    expect(passwordField().enableIMEPersonalizedLearning, isFalse);
    expect(find.byTooltip('Hide password'), findsOneWidget);

    await tester.tap(find.byTooltip('Hide password'));
    await tester.pump();

    expect(passwordField().obscureText, isTrue);
    expect(find.byTooltip('Show password'), findsOneWidget);
  });
}

/// Fails every request the way Dart's TLS does when a server requires a
/// client certificate and got none (TLS 1.3, Go's TLS server).
class _TlsAlertAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => Future.error(
    const HttpException(
      'TLSV1_ALERT_CERTIFICATE_REQUIRED(tls_record.cc:491) error 268436572',
    ),
  );

  @override
  void close({bool force = false}) {}
}
