import '../preferences/preference_store.dart';

/// The user's app lock choice: on or off, and how long the app may stay in
/// the background before it locks again. Kept in the [PreferenceStore].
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

  static const _enabledKey = 'app_lock_enabled';
  static const _timeoutKey = 'app_lock_timeout_seconds';

  final bool enabled;
  final Duration timeout;

  /// The kept choice; off until the user turns the lock on. An unreadable
  /// choice counts as on: the app then asks once, if the device can.
  static Future<AppLockSettings> read(PreferenceStore store) async {
    try {
      final seconds = await store.getInt(_timeoutKey);
      return AppLockSettings(
        enabled: await store.getBool(_enabledKey) ?? false,
        timeout: seconds == null ? defaultTimeout : Duration(seconds: seconds),
      );
    } on Object {
      return const AppLockSettings(enabled: true);
    }
  }

  /// Keeps this choice for the next app start.
  Future<void> write(PreferenceStore store) async {
    await store.setBool(_enabledKey, enabled);
    await store.setInt(_timeoutKey, timeout.inSeconds);
  }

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
