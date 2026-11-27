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
        final ink = theme.extension<AppInk>()!;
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
          'onSurfaceVariant on surface': (c.onSurfaceVariant, c.surface),
          'onSurface on canvas': (c.onSurface, theme.scaffoldBackgroundColor),
          'accent text on surface': (ink.accentText, ink.surface),
          'accent text on canvas': (ink.accentText, ink.canvas),
          'onError on error': (c.onError, c.error),
          'onErrorContainer on errorContainer': (
            c.onErrorContainer,
            c.errorContainer,
          ),
          'accent text on accent soft (accent pill)': (
            ink.accentText,
            ink.accentSoft,
          ),
          'faint on surface': (ink.faint, ink.surface),
          'success on surface (pill)': (ink.success, ink.surface),
          'warn on surface (pill)': (ink.warn, ink.surface),
          'danger on surface': (ink.danger, ink.surface),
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

  test('light mode sits on the neutral Ink canvas with white cards', () {
    final theme = AppTheme.light();

    expect(theme.scaffoldBackgroundColor, const Color(0xFFF1F1F4));
    expect(theme.colorScheme.surface, const Color(0xFFFFFFFF));
  });

  test('dark mode sits on the near-black Ink canvas', () {
    final theme = AppTheme.dark();

    expect(theme.scaffoldBackgroundColor, const Color(0xFF08080B));
    expect(theme.colorScheme.surface, const Color(0xFF141419));
  });

  test('cards are framed by a 1px hairline in the Ink border colour', () {
    for (final (theme, border) in [
      (AppTheme.light(), const Color(0xFFE6E6EC)),
      (AppTheme.dark(), const Color(0xFF25252F)),
    ]) {
      final shape = theme.cardTheme.shape! as RoundedRectangleBorder;
      expect(shape.side.width, 1);
      expect(shape.side.color, border);
    }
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
