import 'dart:async';

import 'package:paperless_ai/core/lock/app_lock_settings.dart';
import 'package:paperless_ai/core/lock/app_switcher_privacy.dart';
import 'package:paperless_ai/core/lock/device_authenticator.dart';

import 'fake_preference_store.dart';

/// Confirms the owner as the device would, with biometrics or the device
/// PIN (device seam).
class FakeDeviceAuthenticator implements DeviceAuthenticator {
  FakeDeviceAuthenticator({
    this.method = UnlockMethod.biometrics,
    this.succeeds = true,
  });

  /// What the device can unlock with.
  UnlockMethod method;

  /// Whether the next prompts confirm the owner; false stands for a
  /// cancelled or failed prompt.
  bool succeeds;

  /// How often the system prompt was shown.
  int prompts = 0;

  /// Runs while the prompt is open, for example to send the app to the
  /// background as the device PIN screen does.
  Future<void> Function()? whilePrompting;

  /// When set, [available] answers only once this completes, as a slow
  /// device does.
  Completer<UnlockMethod>? pendingAvailable;

  @override
  Future<UnlockMethod> available() async =>
      pendingAvailable?.future ?? Future.value(method);

  @override
  Future<bool> authenticate({required String reason}) async {
    prompts++;
    await whilePrompting?.call();
    return method != UnlockMethod.none && succeeds;
  }
}

/// Preferences of a device on which the app lock was turned on.
Future<FakePreferenceStore> lockedPreferences({
  Duration timeout = AppLockSettings.defaultTimeout,
}) async {
  final store = FakePreferenceStore();
  await AppLockSettings(enabled: true, timeout: timeout).write(store);
  return store;
}

/// The app lock choice kept in [preferences].
Future<AppLockSettings> storedLock(FakePreferenceStore preferences) =>
    AppLockSettings.read(preferences);

/// A clock the test moves on by hand.
class FakeClock {
  DateTime now = DateTime(2026, 11, 26, 9);

  void advance(Duration duration) => now = now.add(duration);

  DateTime call() => now;
}

/// Records whether the app asked the system to hide its app-switcher
/// preview (device seam).
class FakeAppSwitcherPrivacy implements AppSwitcherPrivacy {
  bool previewHidden = false;

  @override
  Future<void> hidePreview(bool hidden) async => previewHidden = hidden;
}
