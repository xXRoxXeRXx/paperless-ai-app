import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What Watched Folders need to know about the device (device seam).
abstract interface class DeviceState {
  /// Whether the network now is metered, such as mobile data; true without
  /// any network.
  Future<bool> isMeteredNetwork();

  /// Whether battery optimisation may hold the app's background runs back
  /// for hours.
  Future<bool> isBatteryOptimized();

  /// Opens the system setting where the user exempts the app from battery
  /// optimisation; false when there is none.
  Future<bool> openBatteryOptimizationSettings();

  /// The name the user gave the device in its settings; null where there
  /// is none.
  Future<String?> deviceName();
}

/// [DeviceState] over the `paperless_ai/device_state` channel of the
/// `paperless_device` plugin (packages/paperless_device), so the background
/// run has it too. Off Android, the network counts as unmetered and nothing
/// is optimised.
class DeviceStateChannel implements DeviceState {
  const DeviceStateChannel();

  static const _channel = MethodChannel('paperless_ai/device_state');

  Future<T> _ask<T>(String method, T fallback) async {
    try {
      return await _channel.invokeMethod<T>(method) ?? fallback;
    } on PlatformException {
      return fallback;
    } on MissingPluginException {
      return fallback;
    }
  }

  @override
  Future<bool> isMeteredNetwork() => _ask('isMeteredNetwork', false);

  @override
  Future<bool> isBatteryOptimized() => _ask('isBatteryOptimized', false);

  @override
  Future<bool> openBatteryOptimizationSettings() =>
      _ask('openBatteryOptimizationSettings', false);

  @override
  Future<String?> deviceName() => _ask<String?>('deviceName', null);
}

/// The app's [DeviceState]. Tests override it with a fake.
final deviceStateProvider = Provider<DeviceState>(
  (ref) => const DeviceStateChannel(),
);
