import 'package:paperless_ai/core/lock/app_lock_settings.dart';
import 'package:paperless_ai/core/lock/device_authenticator.dart';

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

  @override
  Future<UnlockMethod> available() async => method;

  @override
  Future<bool> authenticate({required String reason}) async {
    prompts++;
    return method != UnlockMethod.none && succeeds;
  }
}

/// In-memory stand-in for the kept app lock choice (device seam). App
/// pumps that share it stand for a restart on one device.
class FakeAppLockSettingsStore implements AppLockSettingsStore {
  FakeAppLockSettingsStore([this.settings = AppLockSettings.off]);

  AppLockSettings settings;

  @override
  Future<AppLockSettings> read() async => settings;

  @override
  Future<void> write(AppLockSettings settings) async =>
      this.settings = settings;
}
