import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Device seam for "the app has run since it was installed".
///
/// Lives in storage that an uninstall clears. The Keychain survives an
/// uninstall on iOS, so a missing marker means leftover credentials belong
/// to an earlier install.
abstract interface class InstallMarker {
  Future<bool> hasLaunched();

  Future<void> markLaunched();
}

/// Keeps the marker in shared preferences (NSUserDefaults /
/// SharedPreferences), which an uninstall deletes on both platforms.
class SharedPreferencesInstallMarker implements InstallMarker {
  SharedPreferencesInstallMarker([SharedPreferencesAsync? prefs])
    : _prefs = prefs ?? SharedPreferencesAsync();

  static const _key = 'has_launched';

  final SharedPreferencesAsync _prefs;

  @override
  Future<bool> hasLaunched() async => await _prefs.getBool(_key) ?? false;

  @override
  Future<void> markLaunched() => _prefs.setBool(_key, true);
}

/// The install marker. Tests override it with a fake.
final installMarkerProvider = Provider<InstallMarker>(
  (ref) => SharedPreferencesInstallMarker(),
);
