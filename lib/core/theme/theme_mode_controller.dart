import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../preferences/preference_store.dart';

/// The user's theme choice: system, light or dark. Defaults to system and
/// is kept for the next app start. Read the current mode through
/// [themeModeProvider].
final themeModeControllerProvider =
    AsyncNotifierProvider<EnumPreference<ThemeMode>, ThemeMode>(
      () => EnumPreference(
        key: 'theme_mode',
        values: ThemeMode.values,
        fallback: ThemeMode.system,
      ),
    );

/// The theme mode to show: the user's choice, or system while it loads.
final themeModeProvider = Provider<ThemeMode>(
  (ref) => ref.watch(themeModeControllerProvider).value ?? ThemeMode.system,
);
