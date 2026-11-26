import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('iOS explains why the app uses the camera', () {
    // Without it, iOS ends the app when the scanner opens the camera.
    final plist = File('ios/Runner/Info.plist').readAsStringSync();

    expect(
      plist,
      matches(RegExp(r'<key>NSCameraUsageDescription</key>\s*<string>.+scan')),
    );
  });

  test('Android scans without a camera permission and keeps backups off', () {
    // The scanner runs in Google Play services, which holds the camera
    // permission. Its plugin brings backup rules the app replaces.
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync()
        .replaceAll(RegExp(r'\s+'), ' ');

    expect(manifest, isNot(contains('android.permission.CAMERA')));
    expect(manifest, contains('android:allowBackup="false"'));
    expect(manifest, contains('tools:replace="android:fullBackupContent"'));
    expect(manifest, contains('tools:remove="android:dataExtractionRules"'));
  });
}
