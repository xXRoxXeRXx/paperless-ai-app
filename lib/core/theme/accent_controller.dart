import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../preferences/preference_store.dart';
import 'accent_tokens.dart';

/// The user's accent choice. Defaults to [AppAccent.system] and is kept for
/// the next app start, like the theme mode (see `theme_mode_controller`).
/// Read the current accent through [accentProvider]; change it with
/// `ref.read(accentControllerProvider.notifier).select(accent)`.
final accentControllerProvider =
    AsyncNotifierProvider<EnumPreference<AppAccent>, AppAccent>(
      () => EnumPreference(
        key: 'accent',
        values: AppAccent.values,
        fallback: AppAccent.system,
      ),
    );

/// The accent to show: the user's choice, or System while it loads.
final accentProvider = Provider<AppAccent>(
  (ref) => ref.watch(accentControllerProvider).value ?? AppAccent.system,
);

/// Extracts the device's dynamic seed colour (Android 12+ Material You
/// wallpaper palette, or desktop OS accent colour). Returns null when the
/// platform offers no dynamic colour (iOS, Android < 12, tests).
final systemSeedColorProvider = FutureProvider<Color?>((ref) async {
  try {
    final corePalette = await DynamicColorPlugin.getCorePalette();
    if (corePalette != null) {
      return Color(corePalette.primary.get(40));
    }
    return await DynamicColorPlugin.getAccentColor();
  } on PlatformException {
    return null;
  } on MissingPluginException {
    return null;
  }
});

/// The resolved OS seed colour, or null while loading / unavailable.
final resolvedSystemSeedProvider = Provider<Color?>(
  (ref) => ref.watch(systemSeedColorProvider).value,
);
