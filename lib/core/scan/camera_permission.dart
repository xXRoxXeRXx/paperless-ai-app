import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the app may use the camera.
enum CameraAccess {
  granted,

  /// Not asked yet: the system asks on first use.
  notAsked,

  /// Denied or restricted; only the system settings can change it.
  denied,
}

/// The camera permission (device seam).
abstract interface class CameraPermission {
  Future<CameraAccess> status();

  /// Shows the system question if it was not asked yet.
  Future<CameraAccess> request();

  /// Opens the app's page in the system settings.
  Future<void> openSettings();
}

/// [CameraPermission] of the device.
///
/// On iOS it asks AVFoundation through the `paperless_ai/camera` channel
/// in ios/Runner/AppDelegate.swift. On Android the document scanner runs
/// in Google Play services, which holds the camera permission itself, so
/// the app needs none; the same channel in MainActivity.kt only opens the
/// app's settings page.
class DeviceCameraPermission implements CameraPermission {
  const DeviceCameraPermission();

  static const _channel = MethodChannel('paperless_ai/camera');

  Future<CameraAccess> _call(String method) async {
    if (defaultTargetPlatform != TargetPlatform.iOS) {
      return CameraAccess.granted;
    }
    final status = await _channel.invokeMethod<String>(method);
    return switch (status) {
      'granted' => CameraAccess.granted,
      'notAsked' => CameraAccess.notAsked,
      _ => CameraAccess.denied,
    };
  }

  @override
  Future<CameraAccess> status() => _call('status');

  @override
  Future<CameraAccess> request() => _call('request');

  @override
  Future<void> openSettings() => _channel.invokeMethod<void>('openSettings');
}

/// The app's [CameraPermission]. Override in tests with a fake.
final cameraPermissionProvider = Provider<CameraPermission>(
  (ref) => const DeviceCameraPermission(),
);
