import 'package:paperless_ai/core/install/install_marker.dart';
import 'package:paperless_ai/core/preferences/preference_store.dart';

/// In-memory stand-in for shared preferences (device seam). Hand the same
/// instance to a second pump to simulate an app restart.
///
/// Defaults to an already-launched install, so tests that do not care about
/// a fresh install keep their stored credentials.
class FakePreferenceStore implements PreferenceStore {
  FakePreferenceStore({bool launched = true}) {
    if (launched) values[InstallMarker.key] = true;
  }

  /// Preferences as found on the first launch after an install.
  FakePreferenceStore.freshInstall() : this(launched: false);

  /// What is stored, by key.
  final Map<String, Object> values = {};

  @override
  Future<String?> getString(String key) async => values[key] as String?;

  @override
  Future<void> setString(String key, String value) async => values[key] = value;

  @override
  Future<int?> getInt(String key) async => values[key] as int?;

  @override
  Future<void> setInt(String key, int value) async => values[key] = value;

  @override
  Future<bool?> getBool(String key) async => values[key] as bool?;

  @override
  Future<void> setBool(String key, bool value) async => values[key] = value;

  @override
  Future<void> remove(String key) async => values.remove(key);
}
