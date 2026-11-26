import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

final _urlField = find.byKey(const Key('connect.url'));
final _keyField = find.byKey(const Key('connect.apiKey'));

Future<void> _openConnectFlow(WidgetTester tester) async {
  await tester.tap(find.text('Connect to an Instance'));
  await tester.pumpAndSettle();
}

Future<void> _enterUrl(WidgetTester tester, String url) async {
  await tester.enterText(_urlField, url);
  await tester.tap(find.text('Next'));
  await tester.pumpAndSettle();
}

Future<void> _enterKeyAndCheck(WidgetTester tester, String key) async {
  await tester.enterText(_keyField, key);
  await tester.tap(find.text('Check connection'));
  await tester.pumpAndSettle();
}

String? _fieldFont(WidgetTester tester, Finder field) => tester
    .widget<EditableText>(
      find.descendant(of: field, matching: find.byType(EditableText)),
    )
    .style
    .fontFamily;

void main() {
  testWidgets('new user connects in three steps and lands on home', (
    tester,
  ) async {
    final store = FakeCredentialStore();
    await pumpTestApp(tester, locale: const Locale('en'), store: store);

    await _openConnectFlow(tester);
    expect(find.text('Step 1 of 3'), findsOneWidget);
    await _enterUrl(tester, FakeInstance.baseUrl);
    expect(find.text('Step 2 of 3'), findsOneWidget);
    await _enterKeyAndCheck(tester, FakeInstance.validKey);

    expect(find.text('You are connected'), findsOneWidget);
    expect(find.textContaining('fake.instance'), findsWidgets);
    expect(store.stored?.apiKey, FakeInstance.validKey);
  });

  testWidgets('a step indicator names the three steps and marks the finished '
      'ones', (tester) async {
    final instance = FakeInstance()..keys.clear();
    await pumpTestApp(tester, locale: const Locale('en'), instance: instance);

    await _openConnectFlow(tester);
    expect(find.text('Connection check'), findsOneWidget);
    expect(find.bySemanticsLabel('Instance URL, done'), findsNothing);

    await _enterUrl(tester, FakeInstance.baseUrl);
    expect(find.bySemanticsLabel('Instance URL, done'), findsOneWidget);
    expect(find.bySemanticsLabel('API Key, done'), findsNothing);

    await _enterKeyAndCheck(tester, FakeInstance.validKey);
    expect(find.bySemanticsLabel('API Key, done'), findsOneWidget);
    expect(find.text('Could not connect'), findsOneWidget);
  });

  testWidgets('step names are translated to German', (tester) async {
    await pumpTestApp(tester, locale: const Locale('de'));

    await tester.tap(find.text('Mit einer Instanz verbinden'));
    await tester.pumpAndSettle();

    expect(find.text('Verbindungsprüfung'), findsOneWidget);
  });

  testWidgets('Instance URL and API Key are typed in Geist Mono', (
    tester,
  ) async {
    await pumpTestApp(tester, locale: const Locale('en'));

    await _openConnectFlow(tester);
    expect(_fieldFont(tester, _urlField), 'Geist Mono');
    await _enterUrl(tester, FakeInstance.baseUrl);
    expect(_fieldFont(tester, _keyField), 'Geist Mono');
  });

  testWidgets('plain http is refused before anything is sent', (tester) async {
    final instance = FakeInstance();
    await pumpTestApp(tester, locale: const Locale('en'), instance: instance);

    await _openConnectFlow(tester);
    await _enterUrl(tester, 'http://fake.instance');

    expect(find.textContaining('must start with https://'), findsOneWidget);
    expect(find.text('Step 1 of 3'), findsOneWidget);
    expect(instance.requests, isEmpty);
  });

  testWidgets('an invalid URL is explained', (tester) async {
    await pumpTestApp(tester, locale: const Locale('en'));

    await _openConnectFlow(tester);
    await _enterUrl(tester, 'not a url');

    expect(find.text('This is not a valid address.'), findsOneWidget);
  });

  final outcomes = <String, (void Function(FakeInstance), String)>{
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
    'invalid or expired key': (
      (f) => f.keys.clear(),
      'The API Key is invalid or has expired.',
    ),
    'missing read permission': (
      (f) => f.keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'chat'}),
      'not allowed to read documents',
    ),
    'missing scope the Instance does not name': (
      (f) => f
        ..keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'chat'})
        ..namesMissingScope = false,
      'This API Key lacks a permission the app needs.',
    ),
    'rate limited': (
      (f) => f.keys[FakeInstance.validKey] = const FakeApiKey(
        rateLimited: true,
        retryAfterSeconds: 42,
      ),
      'Try again in 42 seconds.',
    ),
    'internal error': (
      (f) => f.serverErrorStatus = 500,
      'The Instance reported an internal error (500).',
    ),
    'Instance too old': ((f) => f.version = '4.4.0', 'Paperless-AI 4.4.0'),
    'not Paperless-AI': (
      (f) => f.notPaperlessAi = true,
      'does not look like Paperless-AI',
    ),
    'not set up': ((f) => f.setupRequired = true, 'not finished its setup'),
  };

  outcomes.forEach((name, spec) {
    final (configure, message) = spec;
    testWidgets('connection check shows a message for $name', (tester) async {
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
      await _enterKeyAndCheck(tester, FakeInstance.validKey);

      expect(find.text('Step 3 of 3'), findsOneWidget);
      expect(find.text('Could not connect'), findsOneWidget);
      expect(find.textContaining(message), findsOneWidget);
      expect(store.stored, isNull);
    });
  });

  testWidgets('messages are translated to German', (tester) async {
    final instance = FakeInstance()
      ..keys[FakeInstance.validKey] = const FakeApiKey(
        rateLimited: true,
        retryAfterSeconds: 42,
      );
    await pumpTestApp(tester, locale: const Locale('de'), instance: instance);

    await tester.tap(find.text('Mit einer Instanz verbinden'));
    await tester.pumpAndSettle();
    await tester.enterText(_urlField, FakeInstance.baseUrl);
    await tester.tap(find.text('Weiter'));
    await tester.pumpAndSettle();
    await tester.enterText(_keyField, FakeInstance.validKey);
    await tester.tap(find.text('Verbindung prüfen'));
    await tester.pumpAndSettle();

    expect(find.text('Verbindung fehlgeschlagen'), findsOneWidget);
    expect(find.textContaining('in 42 Sekunden'), findsOneWidget);
  });

  testWidgets('user can fix the key after a failed check', (tester) async {
    final instance = FakeInstance();
    await pumpTestApp(tester, locale: const Locale('en'), instance: instance);

    await _openConnectFlow(tester);
    await _enterUrl(tester, FakeInstance.baseUrl);
    await _enterKeyAndCheck(tester, 'pai_zzzz9999_wrongwrongwrongwrong');
    await tester.tap(find.text('Change API Key'));
    await tester.pumpAndSettle();
    await _enterKeyAndCheck(tester, FakeInstance.validKey);

    expect(find.text('You are connected'), findsOneWidget);
  });

  testWidgets('the API Key field hides what is typed', (tester) async {
    await pumpTestApp(tester, locale: const Locale('en'));

    await _openConnectFlow(tester);
    await _enterUrl(tester, FakeInstance.baseUrl);

    final field = tester.widget<TextField>(_keyField);
    expect(field.obscureText, isTrue);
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

      expect(find.text('You are connected'), findsOneWidget);
    });

    testWidgets('app without credentials opens on the start screen', (
      tester,
    ) async {
      await pumpTestApp(tester, locale: const Locale('en'));

      expect(find.text('Connect to an Instance'), findsOneWidget);
    });
  });
}
