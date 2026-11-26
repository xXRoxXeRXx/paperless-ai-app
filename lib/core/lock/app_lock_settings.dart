import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The user's app lock choice: on or off, and how long the app may stay in
/// the background before it locks again.
class AppLockSettings {
  const AppLockSettings({this.enabled = false, this.timeout = defaultTimeout});

  /// Off by default.
  static const off = AppLockSettings();

  static const defaultTimeout = Duration(minutes: 1);

  /// The background times the user can pick; zero locks on every return.
  static const timeouts = [
    Duration.zero,
    Duration(minutes: 1),
    Duration(minutes: 5),
    Duration(minutes: 15),
  ];

  final bool enabled;
  final Duration timeout;

  AppLockSettings copyWith({bool? enabled, Duration? timeout}) =>
      AppLockSettings(
        enabled: enabled ?? this.enabled,
        timeout: timeout ?? this.timeout,
      );

  @override
  bool operator ==(Object other) =>
      other is AppLockSettings &&
      other.enabled == enabled &&
      other.timeout == timeout;

  @override
  int get hashCode => Object.hash(enabled, timeout);
}

/// Where the app lock choice is kept (device seam).
abstract interface class AppLockSettingsStore {
  Future<AppLockSettings> read();

  Future<void> write(AppLockSettings settings);
}

/// Keeps the app lock choice in shared preferences.
class SharedPreferencesAppLockSettingsStore implements AppLockSettingsStore {
  SharedPreferencesAppLockSettingsStore([SharedPreferencesAsync? prefs])
    : _prefs = prefs ?? SharedPreferencesAsync();

  static const _enabledKey = 'app_lock_enabled';
  static const _timeoutKey = 'app_lock_timeout_seconds';

  final SharedPreferencesAsync _prefs;

  @override
  Future<AppLockSettings> read() async {
    final seconds = await _prefs.getInt(_timeoutKey);
    return AppLockSettings(
      enabled: await _prefs.getBool(_enabledKey) ?? false,
      timeout: seconds == null
          ? AppLockSettings.defaultTimeout
          : Duration(seconds: seconds),
    );
  }

  @override
  Future<void> write(AppLockSettings settings) async {
    await _prefs.setBool(_enabledKey, settings.enabled);
    await _prefs.setInt(_timeoutKey, settings.timeout.inSeconds);
  }
}

/// The app lock settings store. Tests override it with a fake.
final appLockSettingsStoreProvider = Provider<AppLockSettingsStore>(
  (ref) => SharedPreferencesAppLockSettingsStore(),
);
