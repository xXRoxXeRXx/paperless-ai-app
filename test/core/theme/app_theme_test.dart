import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/theme/app_tokens.dart';

/// WCAG contrast ratio of two opaque colours.
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final (hi, lo) = la > lb ? (la, lb) : (lb, la);
  return (hi + 0.05) / (lo + 0.05);
}

/// The text styles as widgets get them in a language of [script].
TextTheme _localized(ThemeData theme, ScriptCategory script) =>
    ThemeData.localize(
      theme,
      theme.typography.geometryThemeFor(script),
    ).textTheme;

/// The fifteen regular styles of the type scale by name.
Map<String, TextStyle?> _regular(TextTheme text) => {
  'displayLarge': text.displayLarge,
  'displayMedium': text.displayMedium,
  'displaySmall': text.displaySmall,
  'headlineLarge': text.headlineLarge,
  'headlineMedium': text.headlineMedium,
  'headlineSmall': text.headlineSmall,
  'titleLarge': text.titleLarge,
  'titleMedium': text.titleMedium,
  'titleSmall': text.titleSmall,
  'bodyLarge': text.bodyLarge,
  'bodyMedium': text.bodyMedium,
  'bodySmall': text.bodySmall,
  'labelLarge': text.labelLarge,
  'labelMedium': text.labelMedium,
  'labelSmall': text.labelSmall,
};

/// The emphasised versions by the name of their regular style.
Map<String, TextStyle?> _emphasised(TextTheme text) => {
  'displayLarge': text.displayLargeEmphasized,
  'displayMedium': text.displayMediumEmphasized,
  'displaySmall': text.displaySmallEmphasized,
  'headlineLarge': text.headlineLargeEmphasized,
  'headlineMedium': text.headlineMediumEmphasized,
  'headlineSmall': text.headlineSmallEmphasized,
  'titleLarge': text.titleLargeEmphasized,
  'titleMedium': text.titleMediumEmphasized,
  'titleSmall': text.titleSmallEmphasized,
  'bodyLarge': text.bodyLargeEmphasized,
  'bodyMedium': text.bodyMediumEmphasized,
  'bodySmall': text.bodySmallEmphasized,
  'labelLarge': text.labelLargeEmphasized,
  'labelMedium': text.labelMediumEmphasized,
  'labelSmall': text.labelSmallEmphasized,
};

void main() {
  for (final brightness in Brightness.values) {
    for (final accent in AppAccent.values) {
      test('${accent.name} in ${brightness.name} mode keeps text readable '
          '(at least 4.5:1)', () {
        final theme = AppTheme.build(brightness, accent);
        final c = theme.colorScheme;
        final pairs = {
          'onPrimary on primary': (c.onPrimary, c.primary),
          'onPrimaryContainer on primaryContainer': (
            c.onPrimaryContainer,
            c.primaryContainer,
          ),
          'onSecondary on secondary': (c.onSecondary, c.secondary),
          'onSecondaryContainer on secondaryContainer': (
            c.onSecondaryContainer,
            c.secondaryContainer,
          ),
          'onSurface on surface': (c.onSurface, c.surface),
          'onSurface on surfaceContainer': (c.onSurface, c.surfaceContainer),
          'onSurfaceVariant on surfaceContainer': (
            c.onSurfaceVariant,
            c.surfaceContainer,
          ),
          'onSurface on itemSurface': (c.onSurface, c.itemSurface),
          'onSurfaceVariant on itemSurface': (
            c.onSurfaceVariant,
            c.itemSurface,
          ),
          'onSurface on cardSurface': (c.onSurface, c.cardSurface),
          'onSurface on surfaceContainerHighest': (
            c.onSurface,
            c.surfaceContainerHighest,
          ),
          'onSurface on canvas': (c.onSurface, theme.scaffoldBackgroundColor),
          'primary on itemSurface': (c.primary, c.itemSurface),
          'primary on surfaceContainer': (c.primary, c.surfaceContainer),
          'primary on canvas': (c.primary, theme.scaffoldBackgroundColor),
          'onError on error': (c.onError, c.error),
          'onErrorContainer on errorContainer': (
            c.onErrorContainer,
            c.errorContainer,
          ),
          'error on itemSurface': (c.error, c.itemSurface),
          'error on surfaceContainer': (c.error, c.surfaceContainer),
        };
        for (final MapEntry(key: name, value: (fg, bg)) in pairs.entries) {
          expect(
            _contrast(fg, bg),
            greaterThanOrEqualTo(4.5),
            reason: '$name: $fg on $bg',
          );
        }
      });
    }
  }

  for (final brightness in Brightness.values) {
    test('${brightness.name} mode keeps view items lighter than the page '
        'background (Gmail / Material 3 Expressive hierarchy)', () {
      final theme = AppTheme.build(brightness, AppAccent.iris);
      final c = theme.colorScheme;
      final canvasLum = theme.scaffoldBackgroundColor.computeLuminance();

      expect(theme.scaffoldBackgroundColor, c.pageBackground);
      expect(c.itemSurface.computeLuminance(), greaterThan(canvasLum));
      expect(c.cardSurface.computeLuminance(), greaterThan(canvasLum));
      expect(c.inputPillSurface.computeLuminance(), greaterThan(canvasLum));
      expect(
        c.itemSurface.computeLuminance(),
        greaterThan(c.sheetSurface.computeLuminance()),
      );
    });
  }

  testWidgets('the app bar matches pageBackground at rest and shifts to '
      'scrolledAppBar once scrolled under, with a titleLarge title', (
    tester,
  ) async {
    for (final brightness in Brightness.values) {
      final theme = AppTheme.build(brightness, AppAccent.iris);
      final c = theme.colorScheme;
      final background = theme.appBarTheme.backgroundColor! as WidgetStateColor;

      expect(background.resolve({}), c.pageBackground);
      expect(background.resolve({WidgetState.scrolledUnder}), c.scrolledAppBar);
      expect(theme.appBarTheme.titleTextStyle, isNull);
    }
  });

  test('the navigation bar keeps the secondaryContainer indicator and labels '
      'the active destination in secondary', () {
    final theme = AppTheme.light();
    final nav = theme.navigationBarTheme;

    expect(nav.indicatorColor, isNull);
    expect(nav.backgroundColor, isNull);
    expect(
      nav.labelTextStyle?.resolve({WidgetState.selected})?.color,
      theme.colorScheme.secondary,
    );
  });

  test('a selected list item is on secondaryContainer', () {
    final theme = AppTheme.light();

    expect(
      theme.listTileTheme.selectedTileColor,
      theme.colorScheme.secondaryContainer,
    );
    expect(
      theme.listTileTheme.selectedColor,
      theme.colorScheme.onSecondaryContainer,
    );
  });

  test('switching accent tints the entire theme including surfaces', () {
    final ocean = AppTheme.light(AppAccent.ocean);
    final rose = AppTheme.light(AppAccent.rose);

    expect(ocean.colorScheme.primary, isNot(rose.colorScheme.primary));
    expect(ocean.colorScheme.secondary, isNot(rose.colorScheme.secondary));
    expect(ocean.colorScheme.tertiary, isNot(rose.colorScheme.tertiary));
    expect(ocean.scaffoldBackgroundColor, isNot(rose.scaffoldBackgroundColor));
    expect(
      ocean.colorScheme.surfaceContainerHigh,
      isNot(rose.colorScheme.surfaceContainerHigh),
    );
  });

  test('Indigo comes right after System and shows the colours of the logo', () {
    expect(AppAccent.values.take(2), [AppAccent.system, AppAccent.indigo]);
    expect(
      AppTheme.light(AppAccent.indigo).colorScheme.primary,
      const Color(0xFF5B3FF3),
    );
    expect(
      AppTheme.dark(AppAccent.indigo).colorScheme.primary,
      const Color(0xFFA69BFF),
    );
  });

  test('System accent uses the OS dynamic seed and falls back to Iris when '
      'unavailable', () {
    const dynamicSeed = Color(0xFF007A5E);
    final withSeed = AppTheme.light(AppAccent.system, dynamicSeed);
    final fallback = AppTheme.light(AppAccent.system);
    final iris = AppTheme.light(AppAccent.iris);

    expect(fallback.colorScheme.primary, iris.colorScheme.primary);
    expect(fallback.scaffoldBackgroundColor, iris.scaffoldBackgroundColor);
    expect(withSeed.colorScheme.primary, isNot(iris.colorScheme.primary));
    expect(
      withSeed.scaffoldBackgroundColor,
      isNot(iris.scaffoldBackgroundColor),
    );
  });

  testWidgets('text fields are Material 3 outlined text fields: unfilled, '
      'a 1dp outline, 2dp primary when focused, error colours, 4dp corners', (
    tester,
  ) async {
    final theme = AppTheme.light();
    final colors = theme.colorScheme;
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: const Material(
          child: TextField(decoration: InputDecoration(labelText: 'Title')),
        ),
      ),
    );
    final decoration = tester
        .widget<InputDecorator>(find.byType(InputDecorator))
        .decoration;

    expect(decoration.filled, isFalse);
    for (final (border, color, width) in [
      (decoration.enabledBorder, colors.outline, 1.0),
      (decoration.focusedBorder, colors.primary, 2.0),
      (decoration.errorBorder, colors.error, 1.0),
      (decoration.focusedErrorBorder, colors.error, 2.0),
    ]) {
      final outline = border! as OutlineInputBorder;
      expect(outline.borderSide.color, color);
      expect(outline.borderSide.width, width);
      expect(outline.borderRadius, BorderRadius.circular(4));
    }
  });

  test('chips keep the Material 3 defaults: no app-wide outline or shape '
      'over them', () {
    final chips = AppTheme.light().chipTheme;

    expect(chips.side, isNull);
    expect(chips.shape, isNull);
  });

  for (final brightness in Brightness.values) {
    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      test('regular text looks as on the default Material 3 type scale, in '
          'every script, in ${brightness.name} mode on ${platform.name}', () {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final ours = AppTheme.build(brightness, AppAccent.values.first);
        final material = ThemeData(
          colorScheme: ours.colorScheme,
          fontFamily: AppTypeTokens.family,
        );

        for (final script in ScriptCategory.values) {
          final expected = _regular(_localized(material, script));
          for (final MapEntry(key: name, value: style) in _regular(
            _localized(ours, script),
          ).entries) {
            expect(
              style!.compareTo(expected[name]!),
              RenderComparison.identical,
              reason: '$name in ${script.name}',
            );
          }
        }
      });

      test('emphasised text differs from regular text only in its weight and '
          'keeps the bundled Roboto, in ${brightness.name} mode on '
          '${platform.name}', () {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final text = _localized(
          AppTheme.build(brightness, AppAccent.values.first),
          ScriptCategory.englishLike,
        );
        final emphasised = _emphasised(text);

        for (final MapEntry(key: name, value: style) in _regular(
          text,
        ).entries) {
          final strong = emphasised[name]!;
          expect(style!.fontFamily, 'Roboto', reason: name);
          expect(strong.fontFamily, 'Roboto', reason: name);
          expect(
            strong.fontWeight!.value,
            greaterThan(style.fontWeight!.value),
            reason: name,
          );
          expect(
            strong.copyWith(fontWeight: style.fontWeight).compareTo(style),
            RenderComparison.identical,
            reason: name,
          );
        }
      });
    }
  }

  test('stateLayerOverlay resolves M3 opacities for pressed, focused, hovered '
      'and resting states', () {
    const base = Color(0xFF123456);
    const selected = Color(0xFF654321);
    final overlay = AppTheme.stateLayerOverlay(
      (states) => states.contains(WidgetState.selected) ? selected : base,
    );

    expect(overlay.resolve({}), Colors.transparent);
    expect(
      overlay.resolve({WidgetState.hovered}),
      base.withValues(alpha: 0.08),
    );
    expect(overlay.resolve({WidgetState.focused}), base.withValues(alpha: 0.1));
    expect(overlay.resolve({WidgetState.pressed}), base.withValues(alpha: 0.1));
    expect(
      overlay.resolve({WidgetState.selected, WidgetState.pressed}),
      selected.withValues(alpha: 0.1),
    );
  });
}
