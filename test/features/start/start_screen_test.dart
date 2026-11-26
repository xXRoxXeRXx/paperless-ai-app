import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/test_app.dart';

Future<void> pumpApp(WidgetTester tester, {Locale? locale}) =>
    pumpTestApp(tester, locale: locale);

void main() {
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

  testWidgets('user can switch the app to dark mode', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await pumpApp(tester, locale: const Locale('en'));
    expect(_brightness(tester), Brightness.light);

    await tester.scrollUntilVisible(find.text('Dark'), 200);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();

    expect(_brightness(tester), Brightness.dark);
  });

  testWidgets('system theme follows the device brightness', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    await pumpApp(tester, locale: const Locale('en'));

    expect(_brightness(tester), Brightness.dark);
  });

  testWidgets('user can force light mode on a dark device', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await pumpApp(tester, locale: const Locale('en'));

    await tester.scrollUntilVisible(find.text('Light'), 200);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();

    expect(_brightness(tester), Brightness.light);
  });
}

Brightness _brightness(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(Scaffold))).brightness;
