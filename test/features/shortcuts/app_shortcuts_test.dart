import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_app_shortcuts.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/sign_in.dart';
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

    await signOutFromSettings(tester);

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
          fakeBobApiKey: FakeApiKey(username: 'bob', scopes: readOnly),
        },
      ),
      store: twoAccountsStore(),
      shortcuts: shortcuts,
    );
    expect(shortcuts.titles, contains('Scan paper'));

    await tester.tap(find.byTooltip('Accounts'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('bob'));
    await tester.pumpAndSettle();

    expect(shortcuts.titles, ['Search Documents', 'Archive Chat']);
  });

  testWidgets('while the Capabilities of the next Account are unknown, the '
      'app icon offers no Shortcuts', (tester) async {
    final shortcuts = FakeAppShortcuts();
    final instance = FakeInstance(
      keys: {
        FakeInstance.validKey: const FakeApiKey(username: 'anna'),
        fakeBobApiKey: const FakeApiKey(username: 'bob'),
      },
    );
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: twoAccountsStore(),
      shortcuts: shortcuts,
    );
    expect(shortcuts.items, isNotEmpty);

    // Bob's Capabilities cannot be detected.
    instance.networkFailure = FakeNetworkFailure.unreachable;
    await tester.tap(find.byTooltip('Accounts'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('bob'));
    await tester.pumpAndSettle();

    expect(shortcuts.items, isEmpty);
  });
}
