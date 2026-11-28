import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/widgets/app_list_item.dart';
import 'package:paperless_ai/core/widgets/app_outlined_text_field.dart';
import 'package:paperless_ai/core/widgets/app_tonal_icon.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';
import '../../support/app_shell.dart';

final _urlField = find.byKey(const Key('connect.url'));
final _usernameField = find.byKey(const Key('connect.username'));
final _passwordField = find.byKey(const Key('connect.password'));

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

  testWidgets('Instance URL is typed in Roboto Mono', (tester) async {
    await pumpTestApp(tester, locale: const Locale('en'));

    await _openConnectFlow(tester);
    expect(_fieldFont(tester, _urlField), 'Roboto Mono');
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
    expect(tester.widget<AppListItem>(urlRow).monospaceSubtitle, isTrue);

    expect(find.byType(AutofillGroup), findsOneWidget);
    final usernameTextField = tester.widget<TextField>(_usernameField);
    final passwordTextField = tester.widget<TextField>(_passwordField);
    expect(usernameTextField.autofillHints, contains(AutofillHints.username));
    expect(passwordTextField.autofillHints, contains(AutofillHints.password));
    expect(passwordTextField.obscureText, isTrue);
    expect(find.byType(AppOutlinedTextField), findsNWidgets(2));
  });

  testWidgets('empty username and password are validated before sending', (
    tester,
  ) async {
    final instance = FakeInstance();
    await pumpTestApp(tester, locale: const Locale('en'), instance: instance);

    await _openConnectFlow(tester);
    await _enterUrl(tester, FakeInstance.baseUrl);
    final requestsAfterUrl = instance.requests.length;

    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Enter your username first.'), findsOneWidget);
    expect(find.text('Enter your password first.'), findsOneWidget);
    expect(instance.requests, hasLength(requestsAfterUrl));
  });

  testWidgets('plain http is refused before anything is sent', (tester) async {
    final instance = FakeInstance();
    await pumpTestApp(tester, locale: const Locale('en'), instance: instance);

    await _openConnectFlow(tester);
    await _enterUrl(tester, 'http://fake.instance');

    expect(find.textContaining('must start with https://'), findsOneWidget);
    expect(find.text('Step 1 of 2'), findsOneWidget);
    expect(instance.requests, isEmpty);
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
    'Instance too old': (
      (f) => f.version = '4.7.0',
      'Paperless-AI 4.7.0',
    ),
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
      expect(
        tester.widget<AppListItem>(failure).leadingIconTone,
        AppIconTone.error,
      );
      expect(find.textContaining(message), findsOneWidget);
      expect(instance.requests, hasLength(1));
      expect(instance.requests.single.uri.path, '/api/session');
      expect(
        instance.requests.single.headers.containsKey('x-api-key'),
        isFalse,
      );
      expect(store.stored, isNull);
    });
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
        'disabled password sign-in': (
          (f) => f.passwordLoginEnabled = false,
          FakeInstance.validPassword,
          'Password sign-in is disabled on this Instance.',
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
      expect(
        tester.widget<AppListItem>(failure).leadingIconTone,
        AppIconTone.error,
      );
      expect(find.textContaining(message), findsOneWidget);
      expect(store.stored, isNull);
    });
  });

  testWidgets('sign-in error messages are translated to German', (
    tester,
  ) async {
    final instance = FakeInstance()..passwordLoginEnabled = false;
    await pumpTestApp(tester, locale: const Locale('de'), instance: instance);

    await tester.tap(find.text('Mit einer Instanz verbinden'));
    await tester.pumpAndSettle();
    await tester.enterText(_urlField, FakeInstance.baseUrl);
    await tester.tap(find.text('Weiter'));
    await tester.pumpAndSettle();
    await _signIn(tester, button: 'Anmelden');

    expect(find.text('Anmeldung fehlgeschlagen'), findsOneWidget);
    expect(
      find.text('Die Anmeldung mit Passwort ist auf dieser Instanz deaktiviert.'),
      findsOneWidget,
    );

    instance.passwordLoginEnabled = true;
    await _signIn(tester, password: 'wrong', button: 'Anmelden');
    expect(
      find.text('Benutzername oder Passwort ist falsch.'),
      findsOneWidget,
    );

    instance
      ..signInRateLimited = true
      ..signInRetryAfterSeconds = 42;
    await _signIn(tester, button: 'Anmelden');
    expect(find.textContaining('in 42 Sekunden'), findsOneWidget);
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
}
