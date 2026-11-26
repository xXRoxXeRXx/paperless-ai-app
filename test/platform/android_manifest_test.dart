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

  test('opening a Document in another app asks for no storage or media '
      'access', () {
    // The file opener plugin declares these; the app only hands over files
    // from its own cache, so the merged manifest drops them.
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync()
        .replaceAll(RegExp(r'\s+'), ' ');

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
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync()
        .replaceAll(RegExp(r'\s+'), ' ');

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
}
