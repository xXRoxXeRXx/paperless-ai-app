import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_type.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/widgets/app_outlined_text_field.dart';

import '../../support/app_shell.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/test_app.dart';

Finder _textFieldLabeled(String label) => find.byWidgetPredicate(
  (w) => w is AppOutlinedTextField && w.label == label,
);

final _urlField = _textFieldLabeled('Instance URL');
final _usernameField = _textFieldLabeled('Username');
final _passwordField = _textFieldLabeled('Password');
final _codeField = _textFieldLabeled('Verification code');
final _tokenField = _textFieldLabeled('API Token');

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

Future<void> _enterUrl(WidgetTester tester, String url) async {
  await tester.tap(find.text('Connect to an Instance'));
  await tester.pumpAndSettle();
  await tester.enterText(_urlField, url);
  await tester.tap(find.text('Next'));
  await tester.pumpAndSettle();
}

Future<void> _signIn(
  WidgetTester tester, {
  String username = FakeNgxInstance.validUsername,
  String password = FakeNgxInstance.validPassword,
}) async {
  await tester.enterText(_usernameField, username);
  await tester.enterText(_passwordField, password);
  await _tapButton(tester, 'Sign in');
}

const _mfaUser = FakeNgxUser(
  id: 4,
  username: 'robin',
  password: 'another-secret-password',
  token: 'fedcba9876543210fedcba9876543210fedcba98',
  mfaCode: '246810',
);

void main() {
  testWidgets('a Paperless-ngx Instance is detected and named on step 2', (
    tester,
  ) async {
    final ngx = FakeNgxInstance();
    await pumpTestApp(tester, locale: const Locale('en'), httpAdapter: ngx);

    await _enterUrl(tester, FakeNgxInstance.baseUrl);

    expect(find.text('Step 2 of 2'), findsOneWidget);
    expect(find.text('Instance type'), findsOneWidget);
    expect(find.text('Paperless-ngx'), findsOneWidget);
    expect(_usernameField, findsOneWidget);
    expect(find.text('Sign in with an API Token instead'), findsOneWidget);
    for (final request in ngx.requests) {
      expect(request.headers.containsKey('authorization'), isFalse);
    }
  });

  testWidgets('a Paperless-AI Instance offers an API Key, not an API Token', (
    tester,
  ) async {
    await pumpTestApp(tester, locale: const Locale('en'));

    await _enterUrl(tester, FakeInstance.baseUrl);

    expect(find.text('Paperless-AI'), findsOneWidget);
    expect(find.text('Sign in with an API Token instead'), findsNothing);
    expect(find.text('Sign in with an API Key instead'), findsOneWidget);
  });

  testWidgets('the API Token field says where Paperless-ngx shows it', (
    tester,
  ) async {
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      httpAdapter: FakeNgxInstance(),
    );

    await _enterUrl(tester, FakeNgxInstance.baseUrl);
    await _tapButton(tester, 'Sign in with an API Token instead');

    expect(find.textContaining('My Profile'), findsOneWidget);
  });

  testWidgets('signing in with username and password keeps the API Token', (
    tester,
  ) async {
    final ngx = FakeNgxInstance();
    final store = FakeCredentialStore();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      httpAdapter: ngx,
      store: store,
    );

    await _enterUrl(tester, FakeNgxInstance.baseUrl);
    await _signIn(tester);

    expect(overviewScreen, findsOneWidget);
    final stored = store.stored!;
    expect(stored.url, InstanceUrl.parse(FakeNgxInstance.baseUrl));
    expect(stored.instanceType, InstanceType.paperlessNgx);
    expect(stored.apiKey, FakeNgxInstance.validToken);
    final account = store.accounts.active!;
    expect(account.username, FakeNgxInstance.validUsername);
    expect(account.displayName, 'Casey Jones');
    final tokenRequest = ngx.requests.firstWhere(
      (r) => r.uri.path == '/api/token/' && r.method == 'POST',
    );
    expect(tokenRequest.data, {
      'username': FakeNgxInstance.validUsername,
      'password': FakeNgxInstance.validPassword,
    });
  });

  testWidgets('a wrong password is explained and nothing is stored', (
    tester,
  ) async {
    final store = FakeCredentialStore();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      httpAdapter: FakeNgxInstance(),
      store: store,
    );

    await _enterUrl(tester, FakeNgxInstance.baseUrl);
    await _signIn(tester, password: 'wrong');

    expect(find.text('Step 2 of 2'), findsOneWidget);
    expect(find.text('The username or password is incorrect.'), findsOneWidget);
    expect(store.stored, isNull);
  });

  testWidgets('a user with two-factor sign-in enters the code next', (
    tester,
  ) async {
    final ngx = FakeNgxInstance(users: [_mfaUser]);
    final store = FakeCredentialStore();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      httpAdapter: ngx,
      store: store,
    );

    await _enterUrl(tester, FakeNgxInstance.baseUrl);
    await _signIn(
      tester,
      username: _mfaUser.username,
      password: _mfaUser.password,
    );
    expect(_codeField, findsOneWidget);
    expect(find.text('Paperless-ngx'), findsOneWidget);

    await tester.enterText(_codeField, '111111');
    await _tapButton(tester, 'Verify');
    expect(
      find.text(
        'That verification code is not valid. Check the code and try again.',
      ),
      findsOneWidget,
    );
    expect(store.stored, isNull);

    await tester.enterText(_codeField, _mfaUser.mfaCode!);
    await _tapButton(tester, 'Verify');

    expect(overviewScreen, findsOneWidget);
    expect(store.stored!.apiKey, _mfaUser.token);
    expect(store.stored!.instanceType, InstanceType.paperlessNgx);
    final lastTokenRequest = ngx.requests.lastWhere(
      (r) => r.uri.path == '/api/token/' && r.method == 'POST',
    );
    expect(lastTokenRequest.data, {
      'username': _mfaUser.username,
      'password': _mfaUser.password,
      'code': _mfaUser.mfaCode,
    });
  });

  testWidgets('a pasted API Token connects without username and password', (
    tester,
  ) async {
    final ngx = FakeNgxInstance();
    final store = FakeCredentialStore();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      httpAdapter: ngx,
      store: store,
    );

    await _enterUrl(tester, FakeNgxInstance.baseUrl);
    await _tapButton(tester, 'Sign in with an API Token instead');
    expect(_usernameField, findsNothing);
    expect(_tokenField, findsOneWidget);

    await _tapButton(tester, 'Sign in');
    expect(find.text('Enter the API Token first.'), findsOneWidget);

    await tester.enterText(_tokenField, 'not-a-valid-token');
    await _tapButton(tester, 'Sign in');
    expect(
      find.text(
        'This API Token is not valid. Copy it again from your Paperless-ngx '
        'profile.',
      ),
      findsOneWidget,
    );
    expect(store.stored, isNull);

    await tester.enterText(_tokenField, ' ${FakeNgxInstance.validToken} ');
    await _tapButton(tester, 'Sign in');

    expect(overviewScreen, findsOneWidget);
    expect(store.stored!.apiKey, FakeNgxInstance.validToken);
    expect(store.stored!.instanceType, InstanceType.paperlessNgx);
    expect(
      ngx.requests.where(
        (r) => r.uri.path == '/api/token/' && r.method == 'POST',
      ),
      isEmpty,
    );
  });

  testWidgets('switching back from the API Token shows username and password', (
    tester,
  ) async {
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      httpAdapter: FakeNgxInstance(),
    );

    await _enterUrl(tester, FakeNgxInstance.baseUrl);
    await _tapButton(tester, 'Sign in with an API Token instead');
    await _tapButton(tester, 'Sign in with username and password instead');

    expect(_usernameField, findsOneWidget);
    expect(_tokenField, findsNothing);
  });

  testWidgets('a too old Paperless-ngx Instance is refused on step 1', (
    tester,
  ) async {
    final ngx = FakeNgxInstance(
      version: '2.15.3',
      apiVersions: {for (var v = 1; v <= 8; v++) v},
    );
    await pumpTestApp(tester, locale: const Locale('en'), httpAdapter: ngx);

    await _enterUrl(tester, FakeNgxInstance.baseUrl);

    expect(find.text('Step 1 of 2'), findsOneWidget);
    expect(
      find.textContaining('Paperless-ngx 2.16.0 or newer'),
      findsOneWidget,
    );
  });

  testWidgets('a proxy login page in front of the Instance is not detected', (
    tester,
  ) async {
    final ngx = FakeNgxInstance()..behindProxyLogin = true;
    await pumpTestApp(tester, locale: const Locale('en'), httpAdapter: ngx);

    await _enterUrl(tester, FakeNgxInstance.baseUrl);

    expect(find.text('Step 1 of 2'), findsOneWidget);
    expect(_usernameField, findsNothing);
    expect(find.text('Could not connect'), findsOneWidget);
  });

  testWidgets('the Instance type is translated to German', (tester) async {
    await pumpTestApp(
      tester,
      locale: const Locale('de'),
      httpAdapter: FakeNgxInstance(),
    );

    await tester.tap(find.text('Mit einer Instanz verbinden'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byWidgetPredicate(
        (w) => w is AppOutlinedTextField && w.label == 'Adresse der Instanz',
      ),
      FakeNgxInstance.baseUrl,
    );
    await tester.tap(find.text('Weiter'));
    await tester.pumpAndSettle();

    expect(find.text('Instanztyp'), findsOneWidget);
    expect(find.text('Paperless-ngx'), findsOneWidget);
  });
}
