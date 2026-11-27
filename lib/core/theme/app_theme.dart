import 'package:material_ui/material_ui.dart';

import 'app_tokens.dart';

/// Builds the app's light and dark [ThemeData] from the tokens in
/// `app_tokens.dart` and `ink_tokens.dart`.
///
/// This is the single theme layer: Material 3 as the base, coloured with
/// the neutral Ink palette and the chosen [AppAccent] (no seed tinting),
/// and the Material 3 component defaults wherever the app has no reason to
/// differ (`docs/design.md`). Change the look here, not in feature widgets.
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
    // Material 3's type scale as it is, in the bundled Roboto.
    final text = base.textTheme;
    OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: const BorderRadius.all(
            Radius.circular(AppShapeTokens.extraSmall),
          ),
          borderSide: BorderSide(color: color, width: width),
        );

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
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: const StadiumBorder(),
          minimumSize: const Size(64, 52),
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
      // Material 3 outlined text fields (Compose OutlinedTextField
      // tokens): no fill, a 1dp outline, 2dp primary when focused, 4dp
      // corners. Chips keep the Material 3 defaults, so no chip theme.
      inputDecorationTheme: InputDecorationThemeData(
        filled: false,
        border: inputBorder(colors.outline),
        enabledBorder: inputBorder(colors.outline),
        focusedBorder: inputBorder(colors.primary, 2),
        errorBorder: inputBorder(colors.error),
        focusedErrorBorder: inputBorder(colors.error, 2),
        disabledBorder: inputBorder(colors.onSurface.withValues(alpha: 0.12)),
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
      // Material 3 Expressive menus (AppMenuTokens; docs/design.md, Menus).
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(colors.surfaceContainerLow),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shadowColor: WidgetStatePropertyAll(colors.shadow),
          elevation: const WidgetStatePropertyAll(AppMenuTokens.elevation),
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.all(
                Radius.circular(AppMenuTokens.containerRadius),
              ),
            ),
          ),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(
              horizontal: AppMenuTokens.itemInset,
              vertical: AppMenuTokens.verticalPadding,
            ),
          ),
        ),
      ),
      menuButtonTheme: MenuButtonThemeData(
        style: _menuItemStyle(
          colors,
          // The button style replaces the ambient text style, so it carries
          // the size from the typography's geometry (as the app bar title).
          base.typography.englishLike.labelLarge!.merge(text.labelLarge),
        ),
      ),
      // Material 3 snackbars (AppSnackBarTokens; docs/design.md,
      // Snackbars): every SnackBar in the app takes its look from here.
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colors.inverseSurface,
        contentTextStyle: base.typography.englishLike.bodyMedium!
            .merge(text.bodyMedium)
            .copyWith(color: colors.onInverseSurface),
        actionTextColor: colors.inversePrimary,
        elevation: AppSnackBarTokens.elevation,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(
            Radius.circular(AppSnackBarTokens.containerRadius),
          ),
        ),
        insetPadding: const EdgeInsets.all(AppSnackBarTokens.margin),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: ink.sheet,
        modalBackgroundColor: ink.sheet,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: ink.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.extraLarge),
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

  /// A menu item: `onSurface` label and `onSurfaceVariant` icon, or on
  /// `tertiaryContainer` with rounder corners while [WidgetState.selected]
  /// (the chosen option of a choice menu), both at 38% when disabled.
  static ButtonStyle _menuItemStyle(ColorScheme colors, TextStyle label) {
    bool selected(Set<WidgetState> s) => s.contains(WidgetState.selected);
    bool disabled(Set<WidgetState> s) => s.contains(WidgetState.disabled);
    Color dim(Color c, Set<WidgetState> s) =>
        disabled(s) ? c.withValues(alpha: 0.38) : c;
    RoundedRectangleBorder corners(double radius) => RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(radius)),
    );
    return ButtonStyle(
      textStyle: WidgetStatePropertyAll(label),
      backgroundColor: WidgetStateProperty.resolveWith(
        (s) =>
            selected(s) ? dim(colors.tertiaryContainer, s) : Colors.transparent,
      ),
      foregroundColor: WidgetStateProperty.resolveWith(
        (s) => selected(s)
            ? dim(colors.onTertiaryContainer, s)
            : dim(colors.onSurface, s),
      ),
      iconColor: WidgetStateProperty.resolveWith(
        (s) => selected(s)
            ? dim(colors.onTertiaryContainer, s)
            : disabled(s)
            ? dim(colors.onSurface, s)
            : colors.onSurfaceVariant,
      ),
      overlayColor: WidgetStateProperty.resolveWith((s) {
        final base = selected(s)
            ? colors.onTertiaryContainer
            : colors.onSurface;
        if (s.contains(WidgetState.pressed) ||
            s.contains(WidgetState.focused)) {
          return base.withValues(alpha: 0.1);
        }
        if (s.contains(WidgetState.hovered)) {
          return base.withValues(alpha: 0.08);
        }
        return Colors.transparent;
      }),
      iconSize: const WidgetStatePropertyAll(AppMenuTokens.iconSize),
      minimumSize: const WidgetStatePropertyAll(
        Size(AppMenuTokens.itemMinWidth, AppMenuTokens.itemHeight),
      ),
      maximumSize: const WidgetStatePropertyAll(
        Size(AppMenuTokens.itemMaxWidth, double.infinity),
      ),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(
          horizontal: AppMenuTokens.itemHorizontalPadding,
          vertical: AppMenuTokens.itemVerticalPadding,
        ),
      ),
      shape: WidgetStateProperty.resolveWith(
        (s) => corners(
          selected(s)
              ? AppMenuTokens.selectedItemRadius
              : AppMenuTokens.itemRadius,
        ),
      ),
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

/// The Ink colours of the current theme: surfaces, outlines, text, error
/// colours and the chosen accent, including those Material's
/// [ColorScheme] has no role for (`accent2`, the [accentGradient]). Widgets read them with
/// `context.ink`, never raw colours.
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
  Color get danger => palette.danger;
  Color get dangerSoft => palette.dangerSoft;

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
