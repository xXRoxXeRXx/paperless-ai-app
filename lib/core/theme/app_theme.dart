import 'package:material_ui/material_ui.dart';

import 'app_tokens.dart';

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
  /// [accent] using `DynamicSchemeVariant.tonalSpot`.
  static ColorScheme colorScheme(
    Brightness brightness,
    AppAccent accent, {
    Color? systemSeed,
  }) => ColorScheme.fromSeed(
    seedColor: accent.resolveSeed(systemSeed),
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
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

    // The Material 3 small button (AppButtonTokens): 40dp, fully round,
    // 16dp either side, a 20dp icon. Colours are Material's defaults.
    final smallButton = ButtonStyle(
      shape: const WidgetStatePropertyAll(StadiumBorder()),
      minimumSize: const WidgetStatePropertyAll(
        Size(0, AppButtonTokens.height),
      ),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: AppButtonTokens.horizontalPadding),
      ),
      iconSize: const WidgetStatePropertyAll(AppButtonTokens.iconSize),
      textStyle: WidgetStatePropertyAll(text.labelLarge),
    );

    return base.copyWith(
      textTheme: text,
      dividerColor: colors.outlineVariant,
      dividerTheme: DividerThemeData(
        color: colors.outlineVariant,
        thickness: 1,
      ),
      // The Material 3 small app bar (Compose `AppBarTokens`,
      // `AppBarSmallTokens`): `surface`, `surfaceContainer` once content
      // scrolls under it, the title in Material's default `titleLarge`.
      appBarTheme: AppBarTheme(
        backgroundColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.scrolledUnder)
              ? colors.surfaceContainer
              : colors.surface,
        ),
        foregroundColor: colors.onSurface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      filledButtonTheme: FilledButtonThemeData(style: smallButton),
      textButtonTheme: TextButtonThemeData(style: smallButton),
      // Segmented buttons and the navigation bar keep Material's defaults
      // (`secondaryContainer` for the selected segment and indicator); only
      // the navigation bar's active label takes the token colour.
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
      // Compose `NavigationBarTokens`: `ItemActiveLabelTextColor` is
      // `secondary` (Flutter's default is `onSurface`).
      navigationBarTheme: NavigationBarThemeData(
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => text.labelMedium?.copyWith(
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
        backgroundColor: colors.surfaceContainerLow,
        modalBackgroundColor: colors.surfaceContainerLow,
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
      extensions: const [AppThemeTokens.standard],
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

extension AppThemeContext on BuildContext {
  AppThemeTokens get tokens =>
      Theme.of(this).extension<AppThemeTokens>() ?? AppThemeTokens.standard;
}
