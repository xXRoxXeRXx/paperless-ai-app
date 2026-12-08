import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock/now.dart';
import '../../../core/launch/pending_launch.dart';
import '../../../core/lock/app_lock_settings.dart';
import '../../../core/lock/app_switcher_privacy.dart';
import '../../../core/lock/device_authenticator.dart';
import '../../../core/preferences/preference_store.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Builds the localized platform prompt strings for [reason].
AuthPrompt authPrompt(AppLocalizations l10n, {required String reason}) =>
    AuthPrompt(
      reason: reason,
      signInTitle: l10n.appLockPromptTitle,
      signInHint: l10n.appLockPromptHint,
      cancelButton: l10n.cancel,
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

  /// True when the lock is on but the device has no screen lock to
  /// confirm the owner with: the app then opens unlocked, so the owner is
  /// never locked out, and tells the user the lock does nothing for now.
  bool get inactive => settings.enabled && method == UnlockMethod.none;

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

  /// Set while the device is asked again for its screen lock after the
  /// app returned; no prompt opens before it answers.
  Future<void>? _deviceCheck;

  DeviceAuthenticator get _authenticator =>
      ref.read(deviceAuthenticatorProvider);

  @override
  Future<AppLockState> build() async {
    final settings = await AppLockSettings.read(
      ref.watch(preferenceStoreProvider),
    );
    await _hidePreview(settings.enabled);
    final method = settings.enabled
        ? await _authenticator.available()
        : UnlockMethod.none;
    return AppLockState(
      settings: settings,
      // Without a screen lock on the device nobody could unlock the app,
      // and anyone holding the device can open it anyway.
      locked: settings.enabled && method != UnlockMethod.none,
      method: method,
    );
  }

  /// Asks the device to confirm the owner; unlocks when it does.
  Future<void> unlock(AuthPrompt prompt) async {
    await _deviceCheck;
    final current = state.value;
    if (current == null || !current.locked || _authenticating) return;
    if (await _authenticate(prompt)) {
      state = AsyncData(state.requireValue.copyWith(locked: false));
    } else {
      // What a Shortcut asked to open was meant for right now; it does not
      // open by surprise on some later unlock.
      ref.read(pendingLaunchProvider.notifier).drop();
    }
  }

  /// Turns the lock on once the device confirms the owner, so nobody turns
  /// it on who could not unlock it again.
  /// A second call while the prompt is open (a double tap) is cancelled.
  Future<AppLockEnableResult> enable(AuthPrompt prompt) async {
    if (_authenticating) return AppLockEnableResult.cancelled;
    final method = await _authenticator.available();
    if (method == UnlockMethod.none) return AppLockEnableResult.noScreenLock;
    // Checked again: another call may have opened the prompt meanwhile.
    if (_authenticating) return AppLockEnableResult.cancelled;
    if (!await _authenticate(prompt)) return AppLockEnableResult.cancelled;
    final current = await future;
    await _save(current.settings.copyWith(enabled: true), method: method);
    return AppLockEnableResult.enabled;
  }

  /// Turns the lock off once the device confirms the owner, or right away
  /// when the device has no screen lock to confirm with.
  Future<void> disable(AuthPrompt prompt) async {
    if (_authenticating) return;
    if (!(await future).settings.enabled) return;
    final method = await _authenticator.available();
    // Checked again: another call may have opened the prompt meanwhile.
    if (_authenticating) return;
    if (method != UnlockMethod.none && !await _authenticate(prompt)) return;
    final current = await future;
    await _save(current.settings.copyWith(enabled: false));
  }

  /// Keeps how long the app may stay in the background before it locks.
  Future<void> selectTimeout(Duration timeout) async {
    final current = await future;
    await _save(current.settings.copyWith(timeout: timeout));
  }

  Future<void> _save(AppLockSettings settings, {UnlockMethod? method}) async {
    await settings.write(ref.read(preferenceStoreProvider));
    await _hidePreview(settings.enabled);
    state = AsyncData(
      state.requireValue.copyWith(
        settings: settings,
        locked: false,
        method: method,
      ),
    );
  }

  /// The user left the app. A system prompt of the lock itself does not
  /// count.
  void movedToBackground() {
    if (_authenticating || state.value?.settings.enabled != true) return;
    _backgroundSince ??= _now();
  }

  /// The user came back: locks at once when the app was away for the
  /// chosen time, then asks the device again what it unlocks with, as the
  /// owner may have removed or set up the screen lock meanwhile. Without
  /// one the app opens again and the lock turns inactive.
  Future<void> returnedToForeground() async {
    final since = _backgroundSince;
    _backgroundSince = null;
    final current = state.value;
    if (since == null || current == null || !current.settings.enabled) return;
    final elapsed = _now().difference(since);
    if (!elapsed.isNegative && elapsed < current.settings.timeout) return;
    state = AsyncData(current.copyWith(locked: true));
    final check = _recheckDevice();
    _deviceCheck = check;
    try {
      await check;
    } finally {
      if (identical(_deviceCheck, check)) _deviceCheck = null;
    }
  }

  Future<void> _recheckDevice() async {
    final method = await _authenticator.available();
    final latest = state.requireValue;
    state = AsyncData(
      latest.copyWith(
        method: method,
        locked: latest.locked && method != UnlockMethod.none,
      ),
    );
  }

  Future<void> _hidePreview(bool hidden) =>
      ref.read(appSwitcherPrivacyProvider).hidePreview(hidden);

  DateTime _now() => ref.read(nowProvider)();

  Future<bool> _authenticate(AuthPrompt prompt) async {
    _authenticating = true;
    try {
      return await _authenticator.authenticate(prompt);
    } finally {
      _authenticating = false;
    }
  }
}

final appLockControllerProvider =
    AsyncNotifierProvider<AppLockController, AppLockState>(
      AppLockController.new,
    );
