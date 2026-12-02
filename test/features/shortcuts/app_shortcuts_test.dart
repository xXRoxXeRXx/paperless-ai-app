import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

import '../../support/app_shell.dart';
import '../../support/fake_app_shortcuts.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

/// Starts connected to an Instance that allows everything.
Future<void> _start(
  WidgetTester tester,
  FakeAppShortcuts shortcuts, {
  Locale locale = const Locale('en'),
}) => pumpTestApp(
  tester,
  locale: locale,
  store: FakeCredentialStore(fakeInstanceCredentials),
  shortcuts: shortcuts,
);

void main() {
  testWidgets('a connected app offers Scan paper, Search Documents and '
      'Archive Chat on its icon', (tester) async {
    final shortcuts = FakeAppShortcuts();

    await _start(tester, shortcuts);

    expect(shortcuts.titles, [
      'Scan paper',
      'Search Documents',
      'Archive Chat',
    ]);
  });

  testWidgets('the Shortcuts follow the app language', (tester) async {
    final shortcuts = FakeAppShortcuts();

    await _start(tester, shortcuts, locale: const Locale('de'));

    expect(shortcuts.titles, [
      'Papier scannen',
      'Dokumente durchsuchen',
      'Archiv-Chat',
    ]);
  });

  testWidgets('the app icon offers only what the Capabilities allow', (
    tester,
  ) async {
    final shortcuts = FakeAppShortcuts();
    final readOnly = {...FakeApiKey.allScopes}..remove('upload');

    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: FakeInstance(
        ragEnabled: false,
        keys: {FakeInstance.validKey: FakeApiKey(scopes: readOnly)},
      ),
      store: FakeCredentialStore(fakeInstanceCredentials),
      shortcuts: shortcuts,
    );

    expect(shortcuts.titles, ['Search Documents']);
  });

  testWidgets('without an Account the app icon offers no Shortcuts', (
    tester,
  ) async {
    final shortcuts = FakeAppShortcuts();

    await pumpTestApp(tester, locale: const Locale('en'), shortcuts: shortcuts);

    expect(shortcuts.items, isEmpty);
  });

  testWidgets('signing out removes the Shortcuts', (tester) async {
    final shortcuts = FakeAppShortcuts();
    await _start(tester, shortcuts);

    await _signOut(tester);

    expect(find.text('Connect to an Instance'), findsOneWidget);
    expect(shortcuts.items, isEmpty);
  });

  testWidgets('switching Account updates the Shortcuts to its Capabilities', (
    tester,
  ) async {
    final shortcuts = FakeAppShortcuts();
    final readOnly = {...FakeApiKey.allScopes}..remove('upload');
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: FakeInstance(
        keys: {
          FakeInstance.validKey: const FakeApiKey(username: 'anna'),
          _bobKey: FakeApiKey(username: 'bob', scopes: readOnly),
        },
      ),
      store: _twoAccounts(),
      shortcuts: shortcuts,
    );
    expect(shortcuts.titles, contains('Scan paper'));

    await tester.tap(find.byTooltip('Accounts'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('bob'));
    await tester.pumpAndSettle();

    expect(shortcuts.titles, ['Search Documents', 'Archive Chat']);
  });
}

const _bobKey = 'pai_bbbb2222_B0bB0bB0bB0bB0bB0bB0bB0b';

/// Anna (active) and Bob, at the same Instance.
FakeCredentialStore _twoAccounts() {
  final url = InstanceUrl.parse(FakeInstance.baseUrl);
  return FakeCredentialStore()
    ..accounts = AccountList(
      accounts: [
        Account(
          id: 'a1',
          credentials: Credentials(url: url, apiKey: FakeInstance.validKey),
          username: 'anna',
        ),
        Account(
          id: 'b2',
          credentials: Credentials(url: url, apiKey: _bobKey),
          username: 'bob',
        ),
      ],
      activeId: 'a1',
    );
}

/// Signs out of the active Account from Settings.
Future<void> _signOut(WidgetTester tester) async {
  await openSettings(tester);
  final signOut = find.text('Sign out');
  await tester.scrollUntilVisible(signOut, 100);
  await tester.tap(signOut);
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(TextButton, 'Sign out'));
  await tester.pumpAndSettle();
}
