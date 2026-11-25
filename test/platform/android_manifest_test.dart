import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('release builds may use the network to reach the Instance', () {
    // Only the main manifest ships in release builds; the debug and profile
    // manifests declare INTERNET on their own, which hides a missing entry.
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();

    expect(
      manifest,
      contains('<uses-permission android:name="android.permission.INTERNET"/>'),
    );
  });
}
