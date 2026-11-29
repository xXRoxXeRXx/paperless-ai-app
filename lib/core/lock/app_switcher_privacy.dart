import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the system may show the app's content in the app switcher
/// (device seam).
abstract interface class AppSwitcherPrivacy {
  /// True keeps the content out of the system's app-switcher preview.
  Future<void> hidePreview(bool hidden);
}

/// [AppSwitcherPrivacy] of the device.
///
/// On Android the `paperless_ai/app_lock` channel in MainActivity.kt disables
/// the recents screenshot on Android 13+ and toggles `FLAG_SECURE` on Android
/// 8-12; iOS relies on the cover `AppLockGate` paints while the app is
/// inactive.
class DeviceAppSwitcherPrivacy implements AppSwitcherPrivacy {
  const DeviceAppSwitcherPrivacy();

  static const _channel = MethodChannel('paperless_ai/app_lock');

  @override
  Future<void> hidePreview(bool hidden) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>('hidePreview', hidden);
    } on MissingPluginException {
      // Not wired up (for example in a plain Flutter test).
    }
  }
}

/// The app's [AppSwitcherPrivacy]. Override in tests with a fake.
final appSwitcherPrivacyProvider = Provider<AppSwitcherPrivacy>(
  (ref) => const DeviceAppSwitcherPrivacy(),
);
