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

Future<void> _expectSampleComponents(
  WidgetTester tester,
  Brightness brightness,
) async {
  expect(find.text('Theme preview'), findsOneWidget);
  for (final label in ['Filled', 'Tonal', 'Outlined', 'Text']) {
    expect(find.text(label), findsOneWidget, reason: 'button $label');
  }
  expect(find.text('Sample card'), findsOneWidget);
  expect(
    Theme.of(tester.element(find.text('Sample card'))).brightness,
    brightness,
  );
  await tester.scrollUntilVisible(find.text('List item 2'), 200);
  expect(find.text('List item 1'), findsOneWidget);
  expect(find.text('List item 2'), findsOneWidget);
  for (final label in ['Home', 'Search', 'Settings']) {
    expect(find.text(label), findsOneWidget, reason: 'destination $label');
  }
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

      await _expectSampleComponents(tester, brightness);
    });
  }

  testWidgets('theme preview shows the brand, the accent swatches and '
      'the Ink card tones', (tester) async {
    await pumpTestApp(tester, locale: const Locale('en'));

    await _openThemePreview(tester);

    expect(find.text('Paperless-AI'), findsOneWidget);
    for (final accent in ['Iris', 'Ocean', 'Emerald', 'Amber', 'Rose']) {
      expect(find.bySemanticsLabel(accent), findsOneWidget, reason: accent);
    }
    await tester.scrollUntilVisible(find.text('Hero card'), 200);
    expect(find.text('Hero card'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Something went wrong'), 200);
    expect(find.text('Something went wrong'), findsOneWidget);
    for (final pill in ['Accent', 'Success', 'Warning', 'Danger', 'v0.1.0']) {
      await tester.scrollUntilVisible(find.text(pill), 200);
      expect(find.text(pill), findsOneWidget, reason: pill);
    }
  });

  testWidgets('picking an accent in the theme preview recolors it at once', (
    tester,
  ) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await pumpTestApp(tester, locale: const Locale('en'));
    await _openThemePreview(tester);

    await tester.tap(find.bySemanticsLabel('Emerald'));
    await tester.pumpAndSettle();

    expect(
      Theme.of(tester.element(find.text('Sample card'))).colorScheme.primary,
      const Color(0xFF04805A),
    );
  });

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

    await _expectSampleComponents(tester, Brightness.dark);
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
