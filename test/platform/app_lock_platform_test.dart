import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('iOS explains why the app uses Face ID', () {
    // Without it, iOS ends the app when the lock asks for Face ID.
    final plist = File('ios/Runner/Info.plist').readAsStringSync();

    expect(
      plist,
      matches(RegExp(r'<key>NSFaceIDUsageDescription</key>\s*<string>.+')),
    );
  });

  test('Android shows the biometric prompt and can hide the app-switcher '
      'preview', () {
    // local_auth needs a FragmentActivity for the biometric prompt.
    final activity = File(
      'android/app/src/main/kotlin/io/github/xxroxxerxx/paperless_ai/'
      'MainActivity.kt',
    ).readAsStringSync();

    expect(
      activity,
      contains('class MainActivity : FlutterFragmentActivity()'),
    );
    expect(activity, contains('"paperless_ai/app_lock"'));
    expect(activity, contains('setRecentsScreenshotEnabled'));
    expect(
      activity,
      contains('window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)'),
    );
    expect(
      activity,
      contains('window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)'),
    );
  });
}
