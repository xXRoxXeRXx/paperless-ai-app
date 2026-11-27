import 'package:material_ui/material_ui.dart';

import 'app_tokens.dart';

/// Builds the app's light and dark [ThemeData] from the tokens in
/// `app_tokens.dart` and `ink_tokens.dart`.
///
/// This is the single theme layer: Material 3 as the base, coloured with
/// the neutral Ink palette and the chosen [AppAccent] (no seed tinting),
/// with Expressive-style tokens (Geist type, rounder shapes, 1px hairline
/// borders, springy motion) on top. Change the look here, not in feature
/// widgets.
abstract final class AppTheme {
  static ThemeData light([AppAccent accent = AppAccent.iris]) =>
      build(Brightness.light, accent);
  static ThemeData dark([AppAccent accent = AppAccent.iris]) =>
      build(Brightness.dark, accent);

  static ThemeData build(Brightness brightness, AppAccent accent) {
    final ink = AppInk(
      palette: InkPalette.of(brightness),
      accentColors: accent.of(brightness),
    );
    final colors = _colorScheme(brightness, ink);
    final base = ThemeData(
      colorScheme: colors,
      useMaterial3: true,
      fontFamily: AppTypeTokens.family,
    );
    final text = _typography(base.textTheme);
    final hairline = BorderSide(color: ink.border);
    const inputRadius = BorderRadius.all(Radius.circular(AppShapeTokens.input));

    return base.copyWith(
      textTheme: text,
      scaffoldBackgroundColor: ink.canvas,
      canvasColor: ink.canvas,
      dividerColor: ink.border,
      dividerTheme: DividerThemeData(color: ink.border, thickness: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: ink.canvas,
        foregroundColor: ink.text,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        centerTitle: false,
        // Every app bar titles in the Overview's large headline. The text
        // theme carries no sizes until Theme.of merges them in, so the
        // style takes its size from the typography's geometry here.
        titleTextStyle: base.typography.englishLike.headlineSmall
            ?.merge(text.headlineSmall)
            .copyWith(color: ink.text),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: ink.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.large,
          side: hairline,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: const StadiumBorder(),
          minimumSize: const Size(64, 52),
          textStyle: text.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: const StadiumBorder(),
          minimumSize: const Size(64, 52),
          side: BorderSide(color: ink.borderStrong),
          textStyle: text.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: const StadiumBorder(),
          foregroundColor: ink.accentText,
          textStyle: text.labelLarge,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          side: BorderSide(color: ink.borderStrong),
          selectedBackgroundColor: ink.accentSoft,
          selectedForegroundColor: ink.accentText,
        ),
      ),
      chipTheme: ChipThemeData(
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.full),
        side: hairline,
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: ink.surface,
        border: OutlineInputBorder(
          borderRadius: inputRadius,
          borderSide: hairline,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: inputRadius,
          borderSide: hairline,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: inputRadius,
          borderSide: BorderSide(color: ink.accent, width: 1.5),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: ink.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        indicatorColor: ink.accentSoft,
        indicatorShape: const StadiumBorder(),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? ink.accentText
                : ink.muted,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? text.labelMedium?.copyWith(
                  color: ink.text,
                  fontWeight: AppTypeTokens.emphasis,
                )
              : text.labelMedium?.copyWith(color: ink.muted),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: ink.sheet,
        modalBackgroundColor: ink.sheet,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: ink.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.extraLarge,
          side: hairline,
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: ink.muted,
        selectedColor: ink.accentText,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: ink.accent,
        selectionColor: ink.accent.withValues(alpha: 0.22),
        selectionHandleColor: ink.accent,
      ),
      extensions: [AppThemeTokens.standard, ink],
    );
  }

  /// Maps Ink and the accent onto Material's colour roles, explicitly, so
  /// no tonal palette tints the surfaces.
  static ColorScheme _colorScheme(Brightness brightness, AppInk ink) {
    final light = brightness == Brightness.light;
    return ColorScheme(
      brightness: brightness,
      primary: ink.accent,
      onPrimary: ink.onAccent,
      primaryContainer: ink.accentSoft,
      onPrimaryContainer: ink.accentText,
      secondary: ink.accent2,
      // accent-2 is bright in both modes: only dark text reads on it.
      onSecondary: light ? ink.text : ink.canvas,
      secondaryContainer: ink.accentSoft,
      onSecondaryContainer: ink.accentText,
      tertiary: ink.accentStrong,
      onTertiary: ink.onAccent,
      tertiaryContainer: ink.accentSoft,
      onTertiaryContainer: ink.accentText,
      error: ink.danger,
      onError: light ? ink.surface : ink.canvas,
      errorContainer: ink.dangerSoft,
      onErrorContainer: light ? ink.text : ink.danger,
      surface: ink.surface,
      onSurface: ink.text,
      onSurfaceVariant: ink.muted,
      surfaceDim: light ? ink.surface3 : ink.canvas,
      surfaceBright: light ? ink.surface : ink.surface3,
      surfaceContainerLowest: light ? ink.surface : ink.canvas,
      surfaceContainerLow: ink.sheet,
      surfaceContainer: ink.surface2,
      surfaceContainerHigh: ink.surface3,
      surfaceContainerHighest: ink.border,
      outline: ink.borderStrong,
      outlineVariant: ink.border,
      shadow: Colors.black,
      scrim: Colors.black,
      surfaceTint: Colors.transparent,
      inverseSurface: ink.text,
      onInverseSurface: ink.surface,
      inversePrimary: ink.accentSoft,
    );
  }

  /// Expressive typography in Geist: emphasised display, headline, title
  /// and label weights, and tight tracking on display, headline and title.
  static TextTheme _typography(TextTheme base) {
    TextStyle? tight(TextStyle? style, {bool emphasis = false}) =>
        style?.copyWith(
          letterSpacing: (style.fontSize ?? 14) * AppTypeTokens.tightTracking,
          fontWeight: emphasis ? AppTypeTokens.emphasis : null,
        );
    return base.copyWith(
      displayLarge: tight(base.displayLarge),
      displayMedium: tight(base.displayMedium),
      displaySmall: tight(base.displaySmall, emphasis: true),
      headlineLarge: tight(base.headlineLarge, emphasis: true),
      headlineMedium: tight(base.headlineMedium, emphasis: true),
      headlineSmall: tight(base.headlineSmall, emphasis: true),
      titleLarge: tight(base.titleLarge, emphasis: true),
      titleMedium: tight(base.titleMedium, emphasis: true),
      titleSmall: tight(base.titleSmall),
      labelLarge: base.labelLarge?.copyWith(fontWeight: AppTypeTokens.emphasis),
    );
  }
}

/// Tokens Material's [ThemeData] has no slot for (motion), exposed through
/// the theme so widgets read them with `context.tokens`.
@immutable
class AppThemeTokens extends ThemeExtension<AppThemeTokens> {
  const AppThemeTokens({
    required this.motionShort,
    required this.motionMedium,
    required this.springCurve,
  });

  static const standard = AppThemeTokens(
    motionShort: AppMotionTokens.short,
    motionMedium: AppMotionTokens.medium,
    springCurve: AppMotionTokens.springy,
  );

  final Duration motionShort;
  final Duration motionMedium;
  final Curve springCurve;

  @override
  AppThemeTokens copyWith({
    Duration? motionShort,
    Duration? motionMedium,
    Curve? springCurve,
  }) => AppThemeTokens(
    motionShort: motionShort ?? this.motionShort,
    motionMedium: motionMedium ?? this.motionMedium,
    springCurve: springCurve ?? this.springCurve,
  );

  @override
  AppThemeTokens lerp(AppThemeTokens? other, double t) =>
      t < 0.5 ? this : (other ?? this);
}

/// The Ink colours of the current theme: surfaces, hairline borders, text,
/// status colours and the chosen accent, including those Material's
/// [ColorScheme] has no role for (`accent2`, `faint`, `warn`, `info`,
/// `success`). Widgets read them with `context.ink`, never raw colours.
@immutable
class AppInk extends ThemeExtension<AppInk> {
  const AppInk({required this.palette, required this.accentColors});

  /// The light Ink palette with the default accent.
  static final fallback = AppInk(
    palette: InkPalette.light,
    accentColors: AppAccent.iris.light,
  );

  final InkPalette palette;
  final AccentColors accentColors;

  Color get canvas => palette.canvas;
  Color get sheet => palette.sheet;
  Color get surface => palette.surface;
  Color get surface2 => palette.surface2;
  Color get surface3 => palette.surface3;
  Color get border => palette.border;
  Color get borderStrong => palette.borderStrong;
  Color get text => palette.text;
  Color get muted => palette.muted;
  Color get faint => palette.faint;
  Color get danger => palette.danger;
  Color get dangerSoft => palette.dangerSoft;
  Color get warn => palette.warn;
  Color get warnSoft => palette.warnSoft;
  Color get info => palette.info;
  Color get infoSoft => palette.infoSoft;
  Color get success => palette.success;
  Color get successSoft => palette.successSoft;

  Color get accent => accentColors.accent;
  Color get accentStrong => accentColors.accentStrong;
  Color get accentSoft => accentColors.accentSoft;
  Color get accentText => accentColors.accentText;
  Color get accent2 => accentColors.accent2;
  Color get onAccent => accentColors.onAccent;

  /// The brand gradient from the accent to the secondary accent, for brand
  /// marks and AI highlights (upstream `.text-gradient`). Not a background
  /// for text.
  LinearGradient get accentGradient => LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [accent, accent2],
  );

  /// A soft accent glow over the surface, for hero cards (upstream
  /// `.aurora`). Text on it uses [text], readable with every accent.
  LinearGradient get heroGradient => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      accentSoft,
      surface,
      Color.alphaBlend(accent2.withValues(alpha: 0.12), surface),
    ],
    stops: const [0, 0.55, 1],
  );

  @override
  AppInk copyWith({InkPalette? palette, AccentColors? accentColors}) => AppInk(
    palette: palette ?? this.palette,
    accentColors: accentColors ?? this.accentColors,
  );

  @override
  AppInk lerp(AppInk? other, double t) => t < 0.5 ? this : (other ?? this);
}

extension AppThemeContext on BuildContext {
  AppThemeTokens get tokens =>
      Theme.of(this).extension<AppThemeTokens>() ?? AppThemeTokens.standard;

  /// The Ink colours and accent of the current theme.
  AppInk get ink => Theme.of(this).extension<AppInk>() ?? AppInk.fallback;
}
