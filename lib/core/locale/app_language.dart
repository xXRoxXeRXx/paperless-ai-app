import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../preferences/preference_store.dart';

/// The language the user picked for the app.
enum AppLanguage {
  /// The device language, or English when the app does not speak it.
  system(null),
  german(Locale('de')),
  english(Locale('en'));

  const AppLanguage(this.locale);

  /// The locale to force; null follows the device.
  final Locale? locale;
}

/// The user's language choice. Defaults to the system language and is
/// kept for the next app start.
final appLanguageControllerProvider =
    AsyncNotifierProvider<EnumPreference<AppLanguage>, AppLanguage>(
      () => EnumPreference(
        key: 'language',
        values: AppLanguage.values,
        fallback: AppLanguage.system,
      ),
    );

/// The locale the app is forced to; null follows the device.
final appLocaleProvider = Provider<Locale?>(
  (ref) => ref.watch(appLanguageControllerProvider).value?.locale,
);
