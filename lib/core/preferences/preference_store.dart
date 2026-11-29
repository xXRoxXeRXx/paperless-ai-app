import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where the user's settings are kept on the device, so they survive a
/// restart (device seam). Keys are owned by the feature that stores them.
abstract interface class PreferenceStore {
  Future<String?> getString(String key);

  Future<void> setString(String key, String value);

  Future<int?> getInt(String key);

  Future<void> setInt(String key, int value);

  Future<bool?> getBool(String key);

  Future<void> setBool(String key, bool value);

  Future<void> remove(String key);
}

/// [PreferenceStore] in shared preferences.
class SharedPreferenceStore implements PreferenceStore {
  SharedPreferenceStore([SharedPreferencesAsync? prefs])
    : _prefs = prefs ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _prefs;

  @override
  Future<String?> getString(String key) => _prefs.getString(key);

  @override
  Future<void> setString(String key, String value) =>
      _prefs.setString(key, value);

  @override
  Future<int?> getInt(String key) => _prefs.getInt(key);

  @override
  Future<void> setInt(String key, int value) => _prefs.setInt(key, value);

  @override
  Future<bool?> getBool(String key) => _prefs.getBool(key);

  @override
  Future<void> setBool(String key, bool value) => _prefs.setBool(key, value);

  @override
  Future<void> remove(String key) => _prefs.remove(key);
}

/// The app's preference store. Tests override it with a fake.
final preferenceStoreProvider = Provider<PreferenceStore>(
  (ref) => SharedPreferenceStore(),
);

/// One of the [values] of an enum, kept in the [PreferenceStore] under
/// [key] by its name. [fallback] holds until the user picks one, and when
/// the stored name is unknown or unreadable.
///
/// Settings declare one provider per choice, for example the theme:
/// `AsyncNotifierProvider(() => EnumPreference(key: ..., values: ...))`.
class EnumPreference<T extends Enum> extends AsyncNotifier<T> {
  EnumPreference({
    required this.key,
    required this.values,
    required this.fallback,
  });

  final String key;
  final List<T> values;
  final T fallback;

  @override
  Future<T> build() async {
    try {
      final name = await ref.watch(preferenceStoreProvider).getString(key);
      return values.where((v) => v.name == name).firstOrNull ?? fallback;
    } on Object {
      // An unreadable setting must not stop the app.
      return fallback;
    }
  }

  /// Applies [value] at once and keeps it for the next app start.
  Future<void> select(T value) async {
    state = AsyncData(value);
    await ref.read(preferenceStoreProvider).setString(key, value.name);
  }
}
