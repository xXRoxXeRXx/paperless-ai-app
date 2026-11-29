import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paperless_ai/core/widgets/app_brand.dart';
import 'package:paperless_ai/core/widgets/app_list_item.dart';
import 'package:paperless_ai/core/widgets/app_segmented_list.dart';
import 'package:paperless_ai/core/widgets/app_tonal_icon.dart';

import '../../support/test_app.dart';

Future<void> pumpApp(WidgetTester tester, {Locale? locale}) =>
    pumpTestApp(tester, locale: locale);

void main() {
  testWidgets('start screen shows centered brand mark without wordmark text, '
      'four highlights in order, connect button, unofficial badge below, and '
      'no app bar actions', (tester) async {
    await pumpApp(tester, locale: const Locale('en'));

    expect(find.byType(AppBar), findsNothing);
    expect(find.byTooltip('Appearance'), findsNothing);
    expect(find.byTooltip('Settings'), findsNothing);

    expect(find.byType(AppBrandMark), findsOneWidget);
    expect(find.byType(AppWordmark), findsNothing);
    expect(find.text('Paperless-AI'), findsNothing);

    expect(find.text('Welcome to Paperless-AI'), findsOneWidget);
    expect(find.text('Document management'), findsOneWidget);
    expect(find.text('Document scanning'), findsOneWidget);
    expect(find.text('Semantic search'), findsOneWidget);
    expect(find.text('Document chat'), findsOneWidget);
    expect(find.text('Archive Chat'), findsNothing);
    expect(find.text('Your own Instance'), findsNothing);
    expect(find.text('Connect to an Instance'), findsOneWidget);
    expect(find.text('Unofficial community client'), findsOneWidget);
    expect(find.text('Accent colour'), findsNothing);
    expect(find.text('Light'), findsNothing);

    // Highlights appear in the exact required order.
    final docsY = tester.getTopLeft(find.text('Document management')).dy;
    final scanY = tester.getTopLeft(find.text('Document scanning')).dy;
    final searchY = tester.getTopLeft(find.text('Semantic search')).dy;
    final chatY = tester.getTopLeft(find.text('Document chat')).dy;
    expect(docsY, lessThan(scanY));
    expect(scanY, lessThan(searchY));
    expect(searchY, lessThan(chatY));

    // Unofficial community client badge sits below the connect button.
    final connectBottom = tester
        .getBottomLeft(find.text('Connect to an Instance'))
        .dy;
    final badgeTop = tester
        .getTopLeft(find.text('Unofficial community client'))
        .dy;
    expect(badgeTop, greaterThan(connectBottom));
  });

  testWidgets('start screen is native Material 3: highlights are rows of a '
      'segmented list with tonal icons, no cards or pills', (tester) async {
    await pumpApp(tester, locale: const Locale('en'));

    expect(find.byType(Card), findsNothing);
    for (final highlight in [
      'Document management',
      'Document scanning',
      'Semantic search',
      'Document chat',
    ]) {
      final row = find.widgetWithText(AppListItem, highlight);
      expect(row, findsOneWidget, reason: highlight);
      expect(
        tester
            .widget<AppTonalIcon>(
              find.descendant(of: row, matching: find.byType(AppTonalIcon)),
            )
            .tone,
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
    expect(find.text('Dokumentenverwaltung'), findsOneWidget);
    expect(find.text('Scan von Dokumenten'), findsOneWidget);
    expect(find.text('Semantische Suche'), findsOneWidget);
    expect(find.text('Dokument-Chat'), findsOneWidget);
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
    Theme.of(tester.element(find.byType(Scaffold).first)).brightness;
