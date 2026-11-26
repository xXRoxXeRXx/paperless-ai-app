import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paperless_ai/core/widgets/app_brand.dart';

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
}

Brightness _brightness(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(Scaffold))).brightness;
