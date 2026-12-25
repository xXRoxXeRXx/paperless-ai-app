import 'package:material_ui/material_ui.dart';

/// Default seed colour used when [AppAccent.system] has no OS dynamic colour
/// (iOS, Android < 12, tests).
const Color defaultSeedColor = Color(0xFF5B3FF3);

/// The accent choices: [system] (the device's dynamic colour, falling back to
/// Iris) plus six fixed Material 3 seed presets. [system] is the default.
///
/// [indigo] is the colour of the app's logo. It shares its seed with [iris],
/// which Material tones down; indigo keeps the logo's own colours as primary
/// and tints the rest more vividly.
enum AppAccent {
  system(seed: null),
  indigo(
    seed: defaultSeedColor,
    variant: DynamicSchemeVariant.vibrant,
    lightPrimary: defaultSeedColor, // the logo's front leaf
    darkPrimary: Color(0xFFA69BFF), // the logo's back leaf
  ),
  iris(seed: defaultSeedColor),
  ocean(seed: Color(0xFF1D5FE0)),
  emerald(seed: Color(0xFF04805A)),
  amber(seed: Color(0xFFC2570C)),
  rose(seed: Color(0xFFD1204F));

  const AppAccent({
    required this.seed,
    this.variant = DynamicSchemeVariant.tonalSpot,
    this.lightPrimary,
    this.darkPrimary,
  });

  /// The fixed seed colour of this preset, or null for [system].
  final Color? seed;

  /// How Material 3 derives the [ColorScheme] from the seed.
  final DynamicSchemeVariant variant;

  /// The `primary` role in light mode, or null for the one Material derives.
  final Color? lightPrimary;

  /// The `primary` role in dark mode, or null for the one Material derives.
  final Color? darkPrimary;

  /// Resolves the seed colour used to generate the Material 3 [ColorScheme].
  Color resolveSeed([Color? systemSeed]) =>
      seed ?? systemSeed ?? defaultSeedColor;
}
