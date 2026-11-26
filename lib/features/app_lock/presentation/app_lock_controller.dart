import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/lock/app_lock_settings.dart';
import '../../../core/lock/device_authenticator.dart';

/// The time as the app lock sees it. Tests override it to move time on.
final appLockClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// The app lock: the user's choice, whether the app is locked now, and how
/// the device can unlock it.
class AppLockState {
  const AppLockState({
    required this.settings,
    required this.locked,
    required this.method,
  });

  final AppLockSettings settings;

  /// True while the app hides its content until the owner confirms.
  final bool locked;

  /// What the device unlocks with; decides the lock screen's hint.
  final UnlockMethod method;

  AppLockState copyWith({
    AppLockSettings? settings,
    bool? locked,
    UnlockMethod? method,
  }) => AppLockState(
    settings: settings ?? this.settings,
    locked: locked ?? this.locked,
    method: method ?? this.method,
  );
}

/// What came of turning the app lock on.
enum AppLockEnableResult {
  enabled,

  /// The owner cancelled or failed the prompt; the lock stays off.
  cancelled,

  /// The device has no screen lock to confirm the owner with.
  noScreenLock,
}

/// Locks the app on start and after the chosen time in the background,
/// and unlocks it once the device confirms the owner. Off by default.
class AppLockController extends AsyncNotifier<AppLockState> {
  /// When the app went to the background; null while in the foreground.
  DateTime? _backgroundSince;

  /// True while the system prompt is open. The prompt itself can send the
  /// app to the background (the device PIN screen), which must not count.
  bool _authenticating = false;

  DeviceAuthenticator get _authenticator =>
      ref.read(deviceAuthenticatorProvider);

  @override
  Future<AppLockState> build() async {
    final settings = await ref.watch(appLockSettingsStoreProvider).read();
    return AppLockState(
      settings: settings,
      locked: settings.enabled,
      method: settings.enabled
          ? await _authenticator.available()
          : UnlockMethod.none,
    );
  }

  /// Asks the device to confirm the owner; unlocks when it does.
  Future<void> unlock({required String reason}) async {
    final current = state.value;
    if (current == null || !current.locked || _authenticating) return;
    if (await _authenticate(reason)) {
      state = AsyncData(state.requireValue.copyWith(locked: false));
    }
  }

  /// The user left the app. A system prompt of the lock itself does not
  /// count.
  void movedToBackground() {
    if (_authenticating || state.value?.settings.enabled != true) return;
    _backgroundSince ??= _now();
  }

  /// The user came back: locks when the app was away for the chosen time.
  void returnedToForeground() {
    final since = _backgroundSince;
    _backgroundSince = null;
    final current = state.value;
    if (since == null || current == null || !current.settings.enabled) return;
    if (_now().difference(since) >= current.settings.timeout) {
      state = AsyncData(current.copyWith(locked: true));
    }
  }

  DateTime _now() => ref.read(appLockClockProvider)();

  Future<bool> _authenticate(String reason) async {
    _authenticating = true;
    try {
      return await _authenticator.authenticate(reason: reason);
    } finally {
      _authenticating = false;
    }
  }
}

final appLockControllerProvider =
    AsyncNotifierProvider<AppLockController, AppLockState>(
      AppLockController.new,
    );
