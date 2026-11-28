import 'package:flutter/painting.dart';

/// Default seed colour used when [AppAccent.system] has no OS dynamic colour
/// (iOS, Android < 12, tests).
const Color defaultSeedColor = Color(0xFF5B3FF3);

/// The accent choices: [system] (the device's dynamic colour, falling back to
/// Iris) plus five fixed Material 3 seed presets. [system] is the default.
enum AppAccent {
  system(seed: null),
  iris(seed: defaultSeedColor),
  ocean(seed: Color(0xFF1D5FE0)),
  emerald(seed: Color(0xFF04805A)),
  amber(seed: Color(0xFFC2570C)),
  rose(seed: Color(0xFFD1204F));

  const AppAccent({required this.seed});

  /// The fixed seed colour of this preset, or null for [system].
  final Color? seed;

  /// Resolves the seed colour used to generate the Material 3 [ColorScheme].
  Color resolveSeed([Color? systemSeed]) =>
      seed ?? systemSeed ?? defaultSeedColor;
}
