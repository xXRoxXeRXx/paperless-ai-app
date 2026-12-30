import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_navigation_bar.dart';
import 'package:paperless_ai/l10n/generated/app_localizations.dart';

Future<void> _pump(
  WidgetTester tester,
  List<String> labels, {
  double width = 360,
  double textScale = 1,
  EdgeInsets inset = EdgeInsets.zero,
  bool boldText = false,
  double? letterSpacing,
}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 780);
  addTearDown(tester.view.reset);
  return tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          padding: inset,
          viewPadding: inset,
          boldText: boldText,
        ),
        child: MediaQuery.applyTextStyleOverrides(
          lineHeightScaleFactorOverride: null,
          letterSpacingOverride: letterSpacing,
          wordSpacingOverride: null,
          paragraphSpacingOverride: null,
          child: child!,
        ),
      ),
      home: Scaffold(
        bottomNavigationBar: AppNavigationBar(
          selectedIndex: 0,
          onSelected: (_) {},
          destinations: [
            for (final label in labels)
              AppNavigationDestination(
                label: label,
                icon: Icons.circle_outlined,
                selectedIcon: Icons.circle,
              ),
          ],
        ),
      ),
    ),
  );
}

Rect _bar(WidgetTester tester) => tester.getRect(find.byType(NavigationBar));

void main() {
  testWidgets('is 64dp high, with icon and label centred as in the spec', (
    tester,
  ) async {
    await _pump(tester, ['One', 'Two', 'Six']);

    final bar = _bar(tester);
    expect(bar.height, 64);
    final icon = tester.getRect(find.byIcon(Icons.circle));
    final label = tester.getRect(find.text('One'));
    expect(icon.size, const Size.square(24));
    // 6dp, the 32dp pill around the icon, 4dp, the 16dp label, 6dp.
    expect(icon.center.dy - bar.top, 6 + 16);
    expect(label.height, 16);
    expect(label.top - bar.top, 6 + 32 + 4);
    expect(bar.bottom - label.bottom, 6);
    expect(label.center.dx, icon.center.dx);
  });

  testWidgets('the system inset comes on top', (tester) async {
    await _pump(tester, [
      'One',
      'Two',
    ], inset: const EdgeInsets.only(bottom: 24));
    expect(_bar(tester).height, 64 + 24);
  });

  test('the indicator is a pill 56dp wide and 32dp high', () {
    final shape = AppTheme.light().navigationBarTheme.indicatorShape!;
    // Flutter lays it out 64dp wide.
    expect(
      shape.getOuterPath(const Rect.fromLTWH(10, 20, 64, 32)).getBounds(),
      const Rect.fromLTWH(14, 20, 56, 32),
    );
  });

  /// The labels of the app's four tabs in [locale].
  List<String> tabLabels(Locale locale) {
    final l10n = lookupAppLocalizations(locale);
    return [l10n.navOverview, l10n.navDocuments, l10n.navChat, l10n.shareLinks];
  }

  void expectWholeLabels(WidgetTester tester, List<String> labels) {
    final bar = _bar(tester);
    expect(bar.height, greaterThanOrEqualTo(64));
    for (final label in labels) {
      final text = find.text(label);
      final rect = tester.getRect(text);
      expect(rect.top, greaterThan(bar.top), reason: label);
      expect(rect.bottom, lessThanOrEqualTo(bar.bottom - 5.9), reason: label);
      final paragraph = tester.renderObject<RenderParagraph>(text);
      expect(
        paragraph.size.height,
        closeTo(paragraph.getMaxIntrinsicHeight(rect.width), 0.01),
        reason: '$label shows all of its lines',
      );
    }
    expect(tester.takeException(), isNull);
  }

  for (final locale in AppLocalizations.supportedLocales) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('no label is cut off in $locale at text size $scale', (
        tester,
      ) async {
        final labels = tabLabels(locale);
        await _pump(tester, labels, width: 320, textScale: scale);
        expectWholeLabels(tester, labels);
      });
    }

    testWidgets('no label is cut off in $locale with bold text or wider '
        'letter spacing on the device', (tester) async {
      // The real type face: the test font is as wide in bold.
      final roboto = FontLoader('Roboto');
      for (final weight in ['Regular', 'Medium', 'Bold']) {
        roboto.addFont(rootBundle.load('assets/fonts/Roboto-$weight.ttf'));
      }
      await tester.runAsync(roboto.load);
      final labels = tabLabels(locale);
      // Where a label starts to wrap depends on the width.
      for (var width = 320.0; width <= 430; width += 5) {
        for (final scale in [1.0, 1.3]) {
          await _pump(
            tester,
            labels,
            width: width,
            textScale: scale,
            boldText: true,
          );
          expectWholeLabels(tester, labels);
          await _pump(
            tester,
            labels,
            width: width,
            textScale: scale,
            letterSpacing: 1.5,
          );
          expectWholeLabels(tester, labels);
        }
      }
    });
  }
}
