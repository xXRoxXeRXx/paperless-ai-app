import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A human-readable name for this device (for example `Pixel 8` or
/// `iPhone 15`), sent as `deviceName` when signing in so the issued API Key
/// is easy to recognise in Paperless-AI (device seam; tests override it).
final deviceNameProvider = FutureProvider<String>((ref) async {
  final platform = defaultTargetPlatform;
  try {
    final plugin = DeviceInfoPlugin();
    final String? model = switch (platform) {
      TargetPlatform.android => (await plugin.androidInfo).model,
      TargetPlatform.iOS => await () async {
        final info = await plugin.iosInfo;
        return info.modelName.trim().isNotEmpty ? info.modelName : info.model;
      }(),
      TargetPlatform.macOS => (await plugin.macOsInfo).modelName,
      TargetPlatform.windows => (await plugin.windowsInfo).productName,
      TargetPlatform.linux => (await plugin.linuxInfo).prettyName,
      TargetPlatform.fuchsia => null,
    };
    return formatDeviceName(model, platform: platform);
  } on Object {
    return formatDeviceName(null, platform: platform);
  }
});

/// Returns [model] trimmed when non-empty, otherwise a short OS name for
/// [platform].
String formatDeviceName(String? model, {required TargetPlatform platform}) {
  final trimmed = model?.trim();
  if (trimmed != null && trimmed.isNotEmpty) return trimmed;
  return switch (platform) {
    TargetPlatform.android => 'Android',
    TargetPlatform.iOS => 'iOS',
    TargetPlatform.macOS => 'macOS',
    TargetPlatform.windows => 'Windows',
    TargetPlatform.linux => 'Linux',
    TargetPlatform.fuchsia => 'Fuchsia',
  };
}
