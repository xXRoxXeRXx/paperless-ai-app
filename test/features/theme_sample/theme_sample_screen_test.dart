import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

Future<void> _openThemePreview(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Settings'));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(find.text('Preview theme'), 200);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Preview theme'));
  await tester.pumpAndSettle();
}

void _expectSampleComponents(WidgetTester tester, Brightness brightness) {
  expect(find.text('Theme preview'), findsOneWidget);
  for (final label in ['Filled', 'Tonal', 'Outlined', 'Text']) {
    expect(find.text(label), findsOneWidget, reason: 'button $label');
  }
  expect(find.text('Sample card'), findsOneWidget);
  expect(find.text('List item 1'), findsOneWidget);
  expect(find.text('List item 2'), findsOneWidget);
  for (final label in ['Home', 'Search', 'Settings']) {
    expect(find.text(label), findsOneWidget, reason: 'destination $label');
  }
  expect(
    Theme.of(tester.element(find.text('Sample card'))).brightness,
    brightness,
  );
  expect(Theme.of(tester.element(find.text('Search'))).brightness, brightness);
}

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('theme preview shows buttons, cards, list items and a '
        'navigation bar in ${brightness.name} mode', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await pumpTestApp(tester, locale: const Locale('en'));

      await _openThemePreview(tester);

      _expectSampleComponents(tester, brightness);
    });
  }

  testWidgets('theme preview is reachable while connected', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      store: FakeCredentialStore(
        Credentials(
          url: InstanceUrl.parse(FakeInstance.baseUrl),
          apiKey: FakeInstance.validKey,
        ),
      ),
    );

    await _openThemePreview(tester);

    _expectSampleComponents(tester, Brightness.dark);
  });

  testWidgets('theme preview is translated to German', (tester) async {
    await pumpTestApp(tester, locale: const Locale('de'));

    await tester.tap(find.byTooltip('Einstellungen'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Design-Vorschau'), 200);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Design-Vorschau'));
    await tester.pumpAndSettle();

    expect(find.text('Beispielkarte'), findsOneWidget);
    expect(find.text('Einstellungen'), findsOneWidget);
  });
}
