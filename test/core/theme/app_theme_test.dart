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
          'onSurface on cardSurface': (c.onSurface, c.cardSurface),
          'onSurfaceVariant on cardSurface': (
            c.onSurfaceVariant,
            c.cardSurface,
          ),
          'onSurface on canvas': (c.onSurface, theme.scaffoldBackgroundColor),
          'primary on cardSurface': (c.primary, c.cardSurface),
          'primary on canvas': (c.primary, theme.scaffoldBackgroundColor),
          'onError on error': (c.onError, c.error),
          'onErrorContainer on errorContainer': (
            c.onErrorContainer,
            c.errorContainer,
          ),
          'error on cardSurface': (c.error, c.cardSurface),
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

  test('light mode sets off cards on surfaceContainerLowest against '
      'surfaceContainer canvas', () {
    final theme = AppTheme.light();
    final c = theme.colorScheme;

    expect(theme.scaffoldBackgroundColor, c.surfaceContainer);
    expect(c.cardSurface, c.surfaceContainerLowest);
    expect(c.cardSurface, isNot(theme.scaffoldBackgroundColor));
  });

  test('dark mode sets off cards on surfaceContainer against surface canvas', () {
    final theme = AppTheme.dark();
    final c = theme.colorScheme;

    expect(theme.scaffoldBackgroundColor, c.surface);
    expect(c.cardSurface, c.surfaceContainer);
    expect(c.cardSurface, isNot(theme.scaffoldBackgroundColor));
  });

  test('switching accent tints the entire theme including surfaces', () {
    final ocean = AppTheme.light(AppAccent.ocean);
    final rose = AppTheme.light(AppAccent.rose);

    expect(ocean.colorScheme.primary, isNot(rose.colorScheme.primary));
    expect(ocean.colorScheme.secondary, isNot(rose.colorScheme.secondary));
    expect(ocean.colorScheme.tertiary, isNot(rose.colorScheme.tertiary));
    expect(
      ocean.scaffoldBackgroundColor,
      isNot(rose.scaffoldBackgroundColor),
    );
    expect(
      ocean.colorScheme.surfaceContainerHigh,
      isNot(rose.colorScheme.surfaceContainerHigh),
    );
  });

  test('System accent uses the OS dynamic seed and falls back to Iris when '
      'unavailable', () {
    const dynamicSeed = Color(0xFF007A5E);
    final withSeed = AppTheme.light(AppAccent.system, dynamicSeed);
    final fallback = AppTheme.light(AppAccent.system);
    final iris = AppTheme.light(AppAccent.iris);

    expect(fallback.colorScheme.primary, iris.colorScheme.primary);
    expect(
      fallback.scaffoldBackgroundColor,
      iris.scaffoldBackgroundColor,
    );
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

  test('text is set in the bundled Roboto, on the Material 3 type scale '
      'without changes to tracking or weight', () {
    final text = AppTheme.light().textTheme;
    final material = ThemeData(useMaterial3: true).textTheme;

    expect(text.bodyMedium?.fontFamily, 'Roboto');
    expect(text.titleLarge?.fontFamily, 'Roboto');
    for (final (ours, theirs) in [
      (text.headlineSmall, material.headlineSmall),
      (text.titleLarge, material.titleLarge),
      (text.titleMedium, material.titleMedium),
      (text.labelLarge, material.labelLarge),
    ]) {
      expect(ours?.letterSpacing, theirs?.letterSpacing);
      expect(ours?.fontWeight, theirs?.fontWeight);
    }
  });
}
