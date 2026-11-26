import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dart:typed_data';

import '../../support/fake_credential_store.dart';
import '../../support/fake_preference_store.dart';
import '../../support/test_app.dart';

/// Opens Settings from the app bar of the current screen.
Future<void> openSettings(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Settings'));
  await tester.pumpAndSettle();
}

/// Scrolls Settings until [finder] is fully on screen.
Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 200);
  await tester.pumpAndSettle();
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

/// Simulates an app restart: a fresh app on the same device stores.
Future<void> restart(WidgetTester tester, Future<void> Function() pump) async {
  await tester.pumpWidget(const SizedBox());
  await pump();
}

Brightness _brightness(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(Scaffold).first)).brightness;

void main() {
  group('theme', () {
    testWidgets('user can switch the app to dark mode, and it stays dark '
        'after a restart', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final preferences = FakePreferenceStore();
      Future<void> pump() => pumpTestApp(
        tester,
        locale: const Locale('en'),
        preferences: preferences,
      );
      await pump();
      await openSettings(tester);

      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(_brightness(tester), Brightness.dark);

      await restart(tester, pump);
      expect(_brightness(tester), Brightness.dark);
    });

    testWidgets('user can force light mode on a dark device', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await pumpTestApp(tester, locale: const Locale('en'));
      await openSettings(tester);

      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();

      expect(_brightness(tester), Brightness.light);
    });
  });

  group('language', () {
    testWidgets('user can switch the app to German, and it stays German '
        'after a restart', (tester) async {
      final preferences = FakePreferenceStore();
      Future<void> pump() => pumpTestApp(tester, preferences: preferences);
      await pump();
      await openSettings(tester);

      await tester.tap(find.text('Deutsch'));
      await tester.pumpAndSettle();
      expect(find.text('Einstellungen'), findsOneWidget);

      await restart(tester, pump);
      expect(find.text('Willkommen bei Paperless-AI'), findsOneWidget);
    });

    testWidgets('system language follows the device again', (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('de', 'DE')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      await pumpTestApp(tester);
      await tester.tap(find.byTooltip('Einstellungen'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(find.text('Settings'), findsOneWidget);

      await tester.tap(find.text('System language'));
      await tester.pumpAndSettle();
      expect(find.text('Einstellungen'), findsOneWidget);
    });
  });

  group('cache', () {
    const mb = 1024 * 1024;

    testWidgets('shows how much the cache holds', (tester) async {
      final cache = FakeAppCache()
        ..entries['thumb/1'] = Uint8List(3 * mb)
        ..entries['file/1'] = Uint8List(mb ~/ 2);
      await pumpTestApp(tester, locale: const Locale('en'), cache: cache);
      await openSettings(tester);

      await scrollTo(tester, find.text('3.5 MB'));
      expect(find.text('3.5 MB'), findsOneWidget);
    });

    testWidgets('clear now empties the cache', (tester) async {
      final cache = FakeAppCache()..entries['thumb/1'] = Uint8List(2 * mb);
      await pumpTestApp(tester, locale: const Locale('en'), cache: cache);
      await openSettings(tester);

      await scrollTo(tester, find.text('Clear cache'));
      await tester.tap(find.text('Clear cache'));
      await tester.pumpAndSettle();

      expect(cache.clears, 1);
      expect(find.text('0 B'), findsOneWidget);
    });

    testWidgets('a picked limit is shown and kept after a restart', (
      tester,
    ) async {
      final preferences = FakePreferenceStore();
      Future<void> pump() => pumpTestApp(
        tester,
        locale: const Locale('en'),
        preferences: preferences,
      );
      await pump();
      await openSettings(tester);
      await scrollTo(tester, find.text('Cache limit'));
      expect(find.text('500 MB'), findsOneWidget);

      await tester.tap(find.byTooltip('Change cache limit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1 GB'));
      await tester.pumpAndSettle();
      expect(find.text('1 GB'), findsOneWidget);

      await restart(tester, pump);
      await openSettings(tester);
      await scrollTo(tester, find.text('Cache limit'));
      expect(find.text('1 GB'), findsOneWidget);
    });

    testWidgets('sizes are written the German way', (tester) async {
      final cache = FakeAppCache()..entries['thumb/1'] = Uint8List(mb ~/ 2 * 3);
      await pumpTestApp(tester, locale: const Locale('de'), cache: cache);
      await tester.tap(find.byTooltip('Einstellungen'));
      await tester.pumpAndSettle();

      await scrollTo(tester, find.text('1,5 MB'));
      expect(find.text('1,5 MB'), findsOneWidget);
    });
  });
}
