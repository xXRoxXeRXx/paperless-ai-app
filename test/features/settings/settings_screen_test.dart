import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_preference_store.dart';
import '../../support/test_app.dart';

/// Opens Settings from the app bar of the current screen.
Future<void> openSettings(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Settings'));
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
}
