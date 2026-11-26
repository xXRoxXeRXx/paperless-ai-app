import 'package:material_ui/material_ui.dart';

import 'app_tokens.dart';

/// Builds the app's light and dark [ThemeData] from the tokens in
/// `app_tokens.dart`.
///
/// This is the single theme layer: Material 3 as the base, with
/// Expressive-style tokens (emphasised type, rounder shapes, springy motion)
/// applied on top. Change the look here, not in feature widgets.
abstract final class AppTheme {
  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final colors = ColorScheme.fromSeed(
      seedColor: AppColorTokens.seed,
      brightness: brightness,
    );
    final base = ThemeData(colorScheme: colors, useMaterial3: true);
    final text = _typography(base.textTheme);

    return base.copyWith(
      textTheme: text,
      scaffoldBackgroundColor: colors.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: colors.surface,
        foregroundColor: colors.onSurface,
        centerTitle: false,
        titleTextStyle: text.titleLarge?.copyWith(color: colors.onSurface),
      ),
      cardTheme: const CardThemeData(
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: AppRadii.large),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: const StadiumBorder(),
          minimumSize: const Size(64, 52),
          textStyle: text.labelLarge,
        ),
      ),
      chipTheme: const ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: AppRadii.full),
      ),
      extensions: const [AppThemeTokens.standard],
    );
  }

  /// Expressive typography: emphasised display, headline and label weights.
  static TextTheme _typography(TextTheme base) => base.copyWith(
    displaySmall: base.displaySmall?.copyWith(
      fontWeight: AppTypeTokens.emphasis,
    ),
    headlineMedium: base.headlineMedium?.copyWith(
      fontWeight: AppTypeTokens.emphasis,
    ),
    titleLarge: base.titleLarge?.copyWith(fontWeight: AppTypeTokens.emphasis),
    labelLarge: base.labelLarge?.copyWith(fontWeight: AppTypeTokens.emphasis),
  );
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
