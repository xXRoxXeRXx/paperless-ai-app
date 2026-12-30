import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'app_tokens.dart';

/// Surface colour roles for the Gmail / Material 3 Expressive hierarchy,
/// where elevated view items sit lighter than the page canvas in both modes:
///
/// - **Light mode:** `surfaceContainer` canvas and bottom sheets with
///   `surfaceContainerLowest` (white) list segments, cards, search bars,
///   message field and unselected connected buttons.
/// - **Dark mode:** `surface` canvas and `surfaceContainerLow` bottom sheets
///   with `surfaceContainer` list segments, app-bar search bars and unselected
///   connected buttons, `surfaceContainerHigh` input pills, and
///   `surfaceContainerHighest` filled cards.
extension AppSurfaceRoles on ColorScheme {
  bool get _isLight => brightness == Brightness.light;

  /// Page canvas (`Scaffold.backgroundColor`) and resting app bar.
  Color get pageBackground => _isLight ? surfaceContainer : surface;

  /// App bar once content scrolls under it.
  Color get scrolledAppBar =>
      _isLight ? surfaceContainerHigh : surfaceContainer;

  /// Surface of segmented list items, app-bar search bars and unselected
  /// connected button-group items.
  Color get itemSurface => _isLight ? surfaceContainerLowest : surfaceContainer;

  /// Surface of filled cards (`AppCard`).
  Color get cardSurface =>
      _isLight ? surfaceContainerLowest : surfaceContainerHighest;

  /// Surface of standalone input pills (`AppSearchField`, `AppMessageField`).
  Color get inputPillSurface =>
      _isLight ? surfaceContainerLowest : surfaceContainerHigh;

  /// Surface of modal bottom sheets (darker than [itemSurface] so lists and
  /// search fields inside sheets stand out).
  Color get sheetSurface => _isLight ? surfaceContainer : surfaceContainerLow;
}

/// Builds the app's light and dark [ThemeData] from Material 3's seed-based
/// colour system and the tokens in `app_tokens.dart` and `accent_tokens.dart`.
///
/// This is the single theme layer: Material 3 as the base, tinted end-to-end
/// from the chosen [AppAccent] (or the device's dynamic seed colour when
/// [AppAccent.system] is active), and the Material 3 component defaults
/// wherever the app has no reason to differ (`docs/design.md`). Change the
/// look here, not in feature widgets.
abstract final class AppTheme {
  static ThemeData light([
    AppAccent accent = AppAccent.system,
    Color? systemSeed,
  ]) => build(Brightness.light, accent, systemSeed: systemSeed);

  static ThemeData dark([
    AppAccent accent = AppAccent.system,
    Color? systemSeed,
  ]) => build(Brightness.dark, accent, systemSeed: systemSeed);

  /// Generates the Material 3 tonal [ColorScheme] for [brightness] and
  /// [accent], in the accent's [AppAccent.variant].
  static ColorScheme colorScheme(
    Brightness brightness,
    AppAccent accent, {
    Color? systemSeed,
  }) => ColorScheme.fromSeed(
    seedColor: accent.resolveSeed(systemSeed),
    brightness: brightness,
    dynamicSchemeVariant: accent.variant,
    primary: brightness == Brightness.light
        ? accent.lightPrimary
        : accent.darkPrimary,
  );

  static ThemeData build(
    Brightness brightness,
    AppAccent accent, {
    Color? systemSeed,
  }) {
    final colors = colorScheme(brightness, accent, systemSeed: systemSeed);
    final base = ThemeData(
      colorScheme: colors,
      useMaterial3: true,
      fontFamily: AppTypeTokens.family,
      typography: Typography.material2025(
        platform: defaultTargetPlatform,
        colorScheme: colors,
      ),
    );
    // Material 3 Expressive's type scale as it is, with an emphasised
    // version of every style, in the bundled Roboto.
    final text = base.textTheme;
    OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: const BorderRadius.all(
            Radius.circular(AppShapeTokens.extraSmall),
          ),
          borderSide: BorderSide(color: color, width: width),
        );

    return base.copyWith(
      scaffoldBackgroundColor: colors.pageBackground,
      textTheme: text,
      dividerColor: colors.outlineVariant,
      dividerTheme: DividerThemeData(
        color: colors.outlineVariant,
        thickness: 1,
      ),
      // The Material 3 small app bar: `pageBackground` at rest,
      // `scrolledAppBar` once content scrolls under it, the title in
      // Material's default `titleLarge`.
      appBarTheme: AppBarTheme(
        backgroundColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.scrolledUnder)
              ? colors.scrolledAppBar
              : colors.pageBackground,
        ),
        foregroundColor: colors.onSurface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      // The Material 3 Expressive small button (40dp, 16dp either side, a
      // 20dp icon, `labelLarge`), fully round and 8dp while pressed: all of
      // it the package's defaults. A shape set here would apply to every
      // state and keep the button from changing it.
      filledButtonTheme: const FilledButtonThemeData(
        variant: StyleVariant.material3Expressive,
      ),
      textButtonTheme: const TextButtonThemeData(
        variant: StyleVariant.material3Expressive,
        // Compose's text button has no container when disabled either; the
        // package fills it.
        style: ButtonStyle(
          backgroundColor: WidgetStatePropertyAll(Colors.transparent),
        ),
      ),
      iconButtonTheme: const IconButtonThemeData(
        variant: StyleVariant.material3Expressive,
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
      // Compose `NavigationBarTokens` (AppNavigationBarTokens): lower than
      // Flutter's bar, with a narrower indicator, and
      // `ItemActiveLabelTextColor` is `secondary` (Flutter's default is
      // `onSurface`).
      navigationBarTheme: NavigationBarThemeData(
        height: AppNavigationBarTokens.height,
        indicatorShape: const _NavigationIndicatorShape(),
        // As in the menus, the size comes from the typography's geometry.
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => base.typography.englishLike.labelMedium!
              .merge(text.labelMedium)
              .copyWith(
                color: states.contains(WidgetState.disabled)
                    ? colors.onSurfaceVariant.withValues(
                        alpha: AppOpacityTokens.disabledContent,
                      )
                    : states.contains(WidgetState.selected)
                    ? colors.secondary
                    : colors.onSurfaceVariant,
              ),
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
      // The current Material 3 progress indicators, not those of 2023. The
      // app's own bars are `AppProgressBar`s.
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        // The flag is deprecated, but setting it is the way to opt in until
        // the new look becomes the default.
        // ignore: deprecated_member_use
        year2023: false,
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
        backgroundColor: colors.sheetSurface,
        modalBackgroundColor: colors.sheetSurface,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.extraLarge),
      ),
      // Compose `ListTokens`: a selected item on `secondaryContainer`, its
      // texts and icons in `onSecondaryContainer`.
      listTileTheme: ListTileThemeData(
        iconColor: colors.onSurfaceVariant,
        selectedColor: colors.onSecondaryContainer,
        selectedTileColor: colors.secondaryContainer,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: colors.primary,
        selectionColor: colors.primary.withValues(alpha: 0.22),
        selectionHandleColor: colors.primary,
      ),
    );
  }

  /// Material 3 state layer for interactive surfaces: 10% of [base] while
  /// pressed or focused, 8% while hovered, transparent at rest.
  static WidgetStateProperty<Color?> stateLayerOverlay(
    Color Function(Set<WidgetState> states) base,
  ) => WidgetStateProperty.resolveWith((states) {
    final color = base(states);
    if (states.contains(WidgetState.pressed) ||
        states.contains(WidgetState.focused)) {
      return color.withValues(alpha: AppOpacityTokens.stateLayerPressed);
    }
    if (states.contains(WidgetState.hovered)) {
      return color.withValues(alpha: AppOpacityTokens.stateLayerHovered);
    }
    return Colors.transparent;
  });

  /// A menu item: `onSurface` label and `onSurfaceVariant` icon, or on
  /// `tertiaryContainer` with rounder corners while [WidgetState.selected]
  /// (the chosen option of a choice menu), both at 38% when disabled.
  static ButtonStyle _menuItemStyle(ColorScheme colors, TextStyle label) {
    bool selected(Set<WidgetState> s) => s.contains(WidgetState.selected);
    bool disabled(Set<WidgetState> s) => s.contains(WidgetState.disabled);
    Color dim(Color c, Set<WidgetState> s) =>
        disabled(s) ? c.withValues(alpha: AppOpacityTokens.disabledContent) : c;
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
      overlayColor: stateLayerOverlay(
        (s) => selected(s) ? colors.onTertiaryContainer : colors.onSurface,
      ),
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
}

/// The navigation bar's pill in the width the tokens give it. Flutter lays
/// the indicator out 64dp wide whatever the theme says, so the shape draws
/// itself narrower in the middle of that; the ink of a tap follows it.
class _NavigationIndicatorShape extends ShapeBorder {
  const _NavigationIndicatorShape();

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      const StadiumBorder().getOuterPath(
        Rect.fromCenter(
          center: rect.center,
          width: math.min(rect.width, AppNavigationBarTokens.indicatorWidth),
          height: rect.height,
        ),
        textDirection: textDirection,
      );

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  ShapeBorder scale(double t) => this;
}
