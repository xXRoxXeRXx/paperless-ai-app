import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import 'package:local_auth_android/local_auth_android.dart';
import 'package:local_auth_darwin/local_auth_darwin.dart';

/// Translated strings shown in the platform's biometrics / device PIN prompt.
class AuthPrompt {
  const AuthPrompt({
    required this.reason,
    required this.signInTitle,
    required this.signInHint,
    required this.cancelButton,
  });

  final String reason;
  final String signInTitle;
  final String signInHint;
  final String cancelButton;
}

/// How the device can confirm its owner.
enum UnlockMethod {
  /// Face ID, Touch ID or fingerprint, with the device PIN as fallback.
  biometrics,

  /// No biometrics set up: the device PIN, pattern or passcode.
  deviceCredential,

  /// The device has no screen lock, so the app cannot be locked.
  none,
}

/// The device's owner check (device seam).
abstract interface class DeviceAuthenticator {
  /// What the device can unlock with right now.
  Future<UnlockMethod> available();

  /// Asks the owner to confirm with biometrics, falling back to the device
  /// PIN. True when confirmed; false when cancelled or failed.
  Future<bool> authenticate(AuthPrompt prompt);
}

/// [DeviceAuthenticator] of the platform (local_auth). Android needs a
/// `FlutterFragmentActivity`, iOS `NSFaceIDUsageDescription`.
class LocalAuthDeviceAuthenticator implements DeviceAuthenticator {
  LocalAuthDeviceAuthenticator([LocalAuthentication? auth])
    : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<UnlockMethod> available() async {
    try {
      if (!await _auth.isDeviceSupported()) return UnlockMethod.none;
      final enrolled = await _auth.getAvailableBiometrics();
      return enrolled.isEmpty
          ? UnlockMethod.deviceCredential
          : UnlockMethod.biometrics;
    } on Exception {
      return UnlockMethod.none;
    }
  }

  @override
  Future<bool> authenticate(AuthPrompt prompt) async {
    try {
      // Not biometricOnly: the system offers the device PIN when
      // biometrics fail or are not set up.
      return await _auth.authenticate(
        localizedReason: prompt.reason,
        authMessages: [
          AndroidAuthMessages(
            signInTitle: prompt.signInTitle,
            signInHint: prompt.signInHint,
            cancelButton: prompt.cancelButton,
          ),
          IOSAuthMessages(cancelButton: prompt.cancelButton),
        ],
        persistAcrossBackgrounding: true,
      );
    } on LocalAuthException {
      return false;
    }
  }
}

/// The app's [DeviceAuthenticator]. Override in tests with a fake.
final deviceAuthenticatorProvider = Provider<DeviceAuthenticator>(
  (ref) => LocalAuthDeviceAuthenticator(),
);
