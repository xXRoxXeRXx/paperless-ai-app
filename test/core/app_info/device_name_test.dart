import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/app_info/device_name.dart';

void main() {
  test('prefers a non-empty trimmed model name', () {
    expect(
      formatDeviceName('  Pixel 8  ', platform: TargetPlatform.android),
      'Pixel 8',
    );
  });

  test('falls back to the OS name when the model name is blank', () {
    expect(formatDeviceName('', platform: TargetPlatform.iOS), 'iOS');
    expect(
      formatDeviceName('   ', platform: TargetPlatform.android),
      'Android',
    );
    expect(formatDeviceName(null, platform: TargetPlatform.macOS), 'macOS');
    expect(formatDeviceName(null, platform: TargetPlatform.windows), 'Windows');
    expect(formatDeviceName(null, platform: TargetPlatform.linux), 'Linux');
  });
}
