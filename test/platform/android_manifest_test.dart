import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _readNormalizedManifest() =>
    File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync()
        .replaceAll(RegExp(r'\s+'), ' ');

void main() {
  test('release builds may use the network to reach the Instance', () {
    // Only the main manifest ships in release builds; the debug and profile
    // manifests declare INTERNET on their own, which hides a missing entry.
    final manifest = _readNormalizedManifest();

    expect(
      manifest,
      contains('<uses-permission android:name="android.permission.INTERNET"/>'),
    );
  });

  test('opening a Document in another app asks for no storage or media '
      'access', () {
    // The file opener plugin declares these; the app only hands over files
    // from its own cache, so the merged manifest drops them.
    final manifest = _readNormalizedManifest();

    for (final permission in [
      'READ_EXTERNAL_STORAGE',
      'READ_MEDIA_IMAGES',
      'READ_MEDIA_VIDEO',
      'READ_MEDIA_AUDIO',
    ]) {
      expect(
        manifest,
        contains(
          '<uses-permission android:name="android.permission.$permission" '
          'tools:node="remove"/>',
        ),
      );
    }
  });

  test('the app is offered in the share menu for one or several PDFs and '
      'images', () {
    final manifest = _readNormalizedManifest();

    for (final action in ['SEND', 'SEND_MULTIPLE']) {
      expect(
        manifest,
        contains(
          '<intent-filter> '
          '<action android:name="android.intent.action.$action"/> '
          '<category android:name="android.intent.category.DEFAULT"/> '
          '<data android:mimeType="application/pdf"/> '
          '<data android:mimeType="image/*"/> '
          '</intent-filter>',
        ),
      );
    }
  });

  test('the app is offered in "Open with" for PDFs and images, without '
      'asking to be the default', () {
    final manifest = _readNormalizedManifest();

    expect(
      manifest,
      contains(
        '<intent-filter> '
        '<action android:name="android.intent.action.VIEW"/> '
        '<category android:name="android.intent.category.DEFAULT"/> '
        '<data android:scheme="content"/> '
        '<data android:scheme="file"/> '
        '<data android:mimeType="application/pdf"/> '
        '<data android:mimeType="image/*"/> '
        '</intent-filter>',
      ),
    );
    expect(manifest, isNot(contains('android:priority')));
  });

  test('the sign-in redirect still reaches the single sign-on callback', () {
    final manifest = _readNormalizedManifest();

    expect(
      manifest,
      contains(
        '<intent-filter android:label="flutter_web_auth_2"> '
        '<action android:name="android.intent.action.VIEW"/> '
        '<category android:name="android.intent.category.DEFAULT"/> '
        '<category android:name="android.intent.category.BROWSABLE"/> '
        '<data android:scheme="io.github.xxroxxerxx.paperlessai"/> '
        '</intent-filter>',
      ),
    );
  });

  test('cleartext HTTP traffic is explicitly disabled on Android', () {
    // minSdk is 26, where Android permits cleartext traffic by default on
    // API 26-27 unless the application element opts out explicitly.
    final manifest = _readNormalizedManifest();

    expect(
      manifest,
      matches(
        RegExp(r'<application\b[^>]*\bandroid:usesCleartextTraffic="false"'),
      ),
    );
  });
}
