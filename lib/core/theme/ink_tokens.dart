import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

// Colour tokens: the Ink design system of the Paperless-AI web interface
// (`clusterzx/paperless-ai`, `src/web/styles.css`, MIT licence). The only
// place raw colours live; widgets read them through the theme
// (`Theme.of(context).colorScheme` or `context.ink`).

/// The neutral Ink palette of one brightness: canvas and surfaces, hairline
/// borders, text, and the semantic status colours. Text colours keep at
/// least 4.5:1 contrast on the surfaces they are used on.
@immutable
class InkPalette {
  const InkPalette({
    required this.canvas,
    required this.sheet,
    required this.surface,
    required this.surface2,
    required this.surface3,
    required this.border,
    required this.borderStrong,
    required this.text,
    required this.muted,
    required this.faint,
    required this.danger,
    required this.dangerSoft,
    required this.warn,
    required this.warnSoft,
    required this.info,
    required this.infoSoft,
    required this.success,
    required this.successSoft,
  });

  static const light = InkPalette(
    canvas: Color(0xFFF1F1F4),
    sheet: Color(0xFFFBFBFC),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFF7F7FA),
    surface3: Color(0xFFECECF1),
    border: Color(0xFFE6E6EC),
    borderStrong: Color(0xFFD2D2DB),
    text: Color(0xFF0D0D14),
    muted: Color(0xFF5B5B6A),
    faint: Color(0xFF696977),
    danger: Color(0xFFD02C3C),
    dangerSoft: Color(0xFFFDECEE),
    warn: Color(0xFF965A00),
    warnSoft: Color(0xFFFDF2DF),
    info: Color(0xFF2160D6),
    infoSoft: Color(0xFFE9F0FE),
    success: Color(0xFF12804F),
    successSoft: Color(0xFFE4F6EC),
  );

  static const dark = InkPalette(
    canvas: Color(0xFF08080B),
    sheet: Color(0xFF0E0E12),
    surface: Color(0xFF141419),
    surface2: Color(0xFF1A1A21),
    surface3: Color(0xFF23232B),
    border: Color(0xFF25252F),
    borderStrong: Color(0xFF33333F),
    text: Color(0xFFEDEDF3),
    muted: Color(0xFFA2A2B2),
    faint: Color(0xFF8D8D9D),
    danger: Color(0xFFFF6B78),
    dangerSoft: Color(0xFF3A1419),
    warn: Color(0xFFF5B84C),
    warnSoft: Color(0xFF36270D),
    info: Color(0xFF6EA2FF),
    infoSoft: Color(0xFF14223E),
    success: Color(0xFF4CD68F),
    successSoft: Color(0xFF0F2C1E),
  );

  static InkPalette of(Brightness brightness) =>
      brightness == Brightness.light ? light : dark;

  /// The app background behind cards.
  final Color canvas;

  /// A panel between canvas and surface, such as a bottom sheet.
  final Color sheet;

  /// Cards and other content surfaces.
  final Color surface;

  /// A surface set off from [surface], such as an input or a nested panel.
  final Color surface2;

  /// The most set-off surface, such as a pressed or selected row.
  final Color surface3;

  /// The 1px hairline around cards and inputs.
  final Color border;

  /// A hairline that must stand out more, such as an outlined button.
  final Color borderStrong;
  final Color text;

  /// Secondary text.
  final Color muted;

  /// Tertiary text, such as hints and version pills.
  final Color faint;
  final Color danger;
  final Color dangerSoft;
  final Color warn;
  final Color warnSoft;
  final Color info;
  final Color infoSoft;
  final Color success;
  final Color successSoft;
}

/// The colours of an [AppAccent] in one brightness.
@immutable
class AccentColors {
  const AccentColors({
    required this.accent,
    required this.accentStrong,
    required this.accentSoft,
    required this.accentText,
    required this.accent2,
    required this.onAccent,
  });

  /// The main accent: filled buttons, selection, focus.
  final Color accent;

  /// A stronger accent, for pressed states and emphasis.
  final Color accentStrong;

  /// A soft tint, for containers such as a selected chip or a hero card.
  final Color accentSoft;

  /// Accent text on surfaces and on [accentSoft] (contrast safe).
  final Color accentText;

  /// The secondary accent (`accent-2`), for gradients and glows: not
  /// contrast safe as text on light surfaces.
  final Color accent2;

  /// Text and icons on [accent].
  final Color onAccent;
}

/// The five accent presets of Paperless-AI. [iris] is the default.
enum AppAccent {
  iris(
    swatch: Color(0xFF5B3FF3),
    light: AccentColors(
      accent: Color(0xFF5B3FF3),
      accentStrong: Color(0xFF4A2FDB),
      accentSoft: Color(0xFFEFECFE),
      accentText: Color(0xFF4A2FDB),
      accent2: Color(0xFF0EA5E9),
      onAccent: Color(0xFFFFFFFF),
    ),
    dark: AccentColors(
      accent: Color(0xFF8F7DFF),
      accentStrong: Color(0xFFA899FF),
      accentSoft: Color(0xFF211C45),
      accentText: Color(0xFFB3A8FF),
      accent2: Color(0xFF38BDF8),
      onAccent: Color(0xFF0C0824),
    ),
  ),
  ocean(
    swatch: Color(0xFF1D5FE0),
    light: AccentColors(
      accent: Color(0xFF1D5FE0),
      accentStrong: Color(0xFF174DBB),
      accentSoft: Color(0xFFE8EFFE),
      accentText: Color(0xFF174DBB),
      accent2: Color(0xFF06B6D4),
      onAccent: Color(0xFFFFFFFF),
    ),
    dark: AccentColors(
      accent: Color(0xFF5E9BFF),
      accentStrong: Color(0xFF84B3FF),
      accentSoft: Color(0xFF13254A),
      accentText: Color(0xFF93BCFF),
      accent2: Color(0xFF22D3EE),
      onAccent: Color(0xFF06142E),
    ),
  ),
  emerald(
    swatch: Color(0xFF04805A),
    light: AccentColors(
      accent: Color(0xFF04805A),
      accentStrong: Color(0xFF036A4A),
      accentSoft: Color(0xFFE2F6EE),
      accentText: Color(0xFF036A4A),
      accent2: Color(0xFF84CC16),
      onAccent: Color(0xFFFFFFFF),
    ),
    dark: AccentColors(
      accent: Color(0xFF34D39B),
      accentStrong: Color(0xFF5EE2B4),
      accentSoft: Color(0xFF0F3326),
      accentText: Color(0xFF6EE7B7),
      accent2: Color(0xFFA3E635),
      onAccent: Color(0xFF03140D),
    ),
  ),
  amber(
    swatch: Color(0xFFC2570C),
    light: AccentColors(
      accent: Color(0xFFB4500A),
      accentStrong: Color(0xFF933F06),
      accentSoft: Color(0xFFFDF0E3),
      accentText: Color(0xFF933F06),
      accent2: Color(0xFFEAB308),
      onAccent: Color(0xFFFFFFFF),
    ),
    dark: AccentColors(
      accent: Color(0xFFFB9F45),
      accentStrong: Color(0xFFFDB876),
      accentSoft: Color(0xFF3A240F),
      accentText: Color(0xFFFDBA74),
      accent2: Color(0xFFFACC15),
      onAccent: Color(0xFF1F1003),
    ),
  ),
  rose(
    swatch: Color(0xFFD1204F),
    light: AccentColors(
      accent: Color(0xFFD1204F),
      accentStrong: Color(0xFFB01740),
      accentSoft: Color(0xFFFDE9EE),
      accentText: Color(0xFFB01740),
      accent2: Color(0xFFF97316),
      onAccent: Color(0xFFFFFFFF),
    ),
    dark: AccentColors(
      accent: Color(0xFFFF6B8E),
      accentStrong: Color(0xFFFF93AC),
      accentSoft: Color(0xFF3D1420),
      accentText: Color(0xFFFF9DB4),
      accent2: Color(0xFFFB923C),
      onAccent: Color(0xFF2A0510),
    ),
  );

  const AppAccent({
    required this.swatch,
    required this.light,
    required this.dark,
  });

  /// The colour of this preset's dot in the accent picker.
  final Color swatch;
  final AccentColors light;
  final AccentColors dark;

  AccentColors of(Brightness brightness) =>
      brightness == Brightness.light ? light : dark;
}
