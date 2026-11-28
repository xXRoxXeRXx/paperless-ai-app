import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paperless_ai/core/theme/accent_picker.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/theme/app_tokens.dart';
import 'package:paperless_ai/core/theme/theme_mode_selector.dart';
import 'package:paperless_ai/core/widgets/app_brand.dart';
import 'package:paperless_ai/core/widgets/app_list_item.dart';
import 'package:paperless_ai/core/widgets/app_segmented_list.dart';
import 'package:paperless_ai/core/widgets/app_tonal_icon.dart';

import '../../support/fake_preference_store.dart';
import '../../support/test_app.dart';

Future<void> pumpApp(WidgetTester tester, {Locale? locale}) =>
    pumpTestApp(tester, locale: locale);

void main() {
  testWidgets('start screen shows the Paperless-AI brand, highlights and the '
      'way to connect, with no settings block', (tester) async {
    await pumpApp(tester, locale: const Locale('en'));

    expect(find.byType(AppBrandMark), findsWidgets);
    expect(find.text('Paperless-AI'), findsWidgets);
    expect(find.text('Unofficial community client'), findsOneWidget);
    expect(find.text('Semantic search'), findsOneWidget);
    expect(find.text('Archive Chat'), findsOneWidget);
    expect(find.text('Your own Instance'), findsOneWidget);
    expect(find.text('Connect to an Instance'), findsOneWidget);
    expect(find.text('Accent colour'), findsNothing);
    expect(find.text('Light'), findsNothing);
  });

  testWidgets('start screen is native Material 3: highlights are rows of a '
      'segmented list with tonal icons, no cards or pills', (tester) async {
    await pumpApp(tester, locale: const Locale('en'));

    expect(find.byType(Card), findsNothing);
    for (final highlight in [
      'Semantic search',
      'Archive Chat',
      'Your own Instance',
    ]) {
      final row = find.widgetWithText(AppListItem, highlight);
      expect(row, findsOneWidget, reason: highlight);
      expect(
        tester.widget<AppListItem>(row).leadingIconTone,
        AppIconTone.secondary,
      );
      expect(
        find.ancestor(of: row, matching: find.byType(AppListSegment)),
        findsOneWidget,
      );
    }
  });

  testWidgets('start screen greets the user in English', (tester) async {
    await pumpApp(tester, locale: const Locale('en'));

    expect(find.text('Welcome to Paperless-AI'), findsOneWidget);
    expect(find.text('Unofficial community client'), findsOneWidget);
  });

  testWidgets('start screen greets the user in German', (tester) async {
    await pumpApp(tester, locale: const Locale('de'));

    expect(find.text('Willkommen bei Paperless-AI'), findsOneWidget);
    expect(find.text('Inoffizieller Community-Client'), findsOneWidget);
  });

  testWidgets('system language is used when no locale is forced', (
    tester,
  ) async {
    tester.platformDispatcher.localesTestValue = const [Locale('de', 'DE')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    await pumpApp(tester);

    expect(find.text('Willkommen bei Paperless-AI'), findsOneWidget);
  });

  testWidgets('unsupported system language falls back to English', (
    tester,
  ) async {
    tester.platformDispatcher.localesTestValue = const [Locale('fr', 'FR')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    await pumpApp(tester);

    expect(find.text('Welcome to Paperless-AI'), findsOneWidget);
  });

  testWidgets('system theme follows the device brightness', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    await pumpApp(tester, locale: const Locale('en'));

    expect(_brightness(tester), Brightness.dark);
  });

  group('appearance sheet', () {
    testWidgets('offers theme mode and all six accents, no theme preview', (
      tester,
    ) async {
      await pumpApp(tester, locale: const Locale('en'));
      await _openAppearanceSheet(tester);

      expect(
        find.descendant(
          of: find.byType(ThemeModeSelector),
          matching: find.text('System'),
        ),
        findsOneWidget,
      );
      expect(find.text('Light'), findsOneWidget);
      expect(find.text('Dark'), findsOneWidget);
      for (final name in [
        'System',
        'Iris',
        'Ocean',
        'Emerald',
        'Amber',
        'Rose',
      ]) {
        expect(
          find.descendant(
            of: find.byType(AccentPicker),
            matching: find.bySemanticsLabel(name),
          ),
          findsOneWidget,
        );
      }
      expect(find.text('Preview theme'), findsNothing);
    });

    testWidgets('user can switch to dark mode and the Ocean accent from '
        'Start, and both stay after a restart', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final preferences = FakePreferenceStore();
      Future<void> pump() => pumpTestApp(
        tester,
        locale: const Locale('en'),
        preferences: preferences,
      );
      await pump();
      await _openAppearanceSheet(tester);

      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Ocean'));
      await tester.pumpAndSettle();
      expect(_brightness(tester), Brightness.dark);

      await tester.pumpWidget(const SizedBox());
      await pump();
      expect(_brightness(tester), Brightness.dark);
      final expected = AppTheme.dark(AppAccent.ocean).colorScheme;
      expect(_colors(tester).primary, expected.primary);
      expect(_colors(tester).surface, expected.surface);
    });

    testWidgets('Settings stay reachable from Start', (tester) async {
      await pumpApp(tester, locale: const Locale('en'));

      expect(find.byTooltip('Settings'), findsOneWidget);
    });
  });
}

Future<void> _openAppearanceSheet(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Appearance'));
  await tester.pumpAndSettle();
}

ColorScheme _colors(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(Scaffold).first)).colorScheme;

Brightness _brightness(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(Scaffold).first)).brightness;
