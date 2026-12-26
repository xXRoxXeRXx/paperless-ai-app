import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/upload/upload_file.dart';

String _readNormalizedManifest() =>
    File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync()
        .replaceAll(RegExp(r'\s+'), ' ');

void main() {
  test('only the system may browse the archive in the file picker', () {
    final manifest = _readNormalizedManifest();
    final start = manifest.indexOf('<provider android:name=".Archive');
    expect(start, isNonNegative);
    final provider = manifest.substring(
      start,
      manifest.indexOf('</provider>', start),
    );

    // Other apps keep Uris with the authority: it never changes.
    expect(
      provider,
      contains(r'android:authorities="${applicationId}.documents"'),
    );
    expect(provider, contains('android:exported="true"'));
    expect(provider, contains('android:grantUriPermissions="true"'));
    expect(
      provider,
      contains('android:permission="android.permission.MANAGE_DOCUMENTS"'),
    );
    expect(
      provider,
      contains('android:name="android.content.action.DOCUMENTS_PROVIDER"'),
    );
    expect(
      manifest,
      contains(
        'android:name=".ArchiveUnlockActivity" android:exported="false"',
      ),
    );
  });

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

  // What the filters of MainActivity offer the app for.
  Set<String> filterTypes(String action) {
    final manifest = _readNormalizedManifest();
    final filter = RegExp(
      '<intent-filter> <action android:name="android.intent.action.$action"/>'
      '(.*?)</intent-filter>',
    ).firstMatch(manifest)!.group(1)!;
    return {
      for (final m in RegExp(r'android:mimeType="([^"]+)"').allMatches(filter))
        m.group(1)!,
    };
  }

  // Every type of UploadFile, the images as one image/*.
  final uploadTypes = {
    for (final type in UploadFile.mimeTypes)
      type.startsWith('image/') ? 'image/*' : type,
  };

  test('the app is offered in the share menu for one or several files of '
      'every type it uploads', () {
    for (final action in ['SEND', 'SEND_MULTIPLE']) {
      expect(
        filterTypes(action),
        uploadTypes.difference({'text/plain', 'message/rfc822'}),
        reason: action,
      );
    }
  });

  test('links, text snippets and e-mail choosers do not offer the app', () {
    for (final action in ['SEND', 'SEND_MULTIPLE']) {
      final types = filterTypes(action);
      expect(types, isNot(contains('text/plain')), reason: action);
      expect(types, isNot(contains('message/rfc822')), reason: action);
      expect(types, isNot(contains('*/*')), reason: action);
      expect(types, isNot(contains('text/*')), reason: action);
    }
  });

  test('the app is offered in "Open with" for every type it uploads, '
      'without asking to be the default', () {
    final manifest = _readNormalizedManifest();

    expect(filterTypes('VIEW'), uploadTypes);
    expect(
      manifest,
      contains(
        '<intent-filter> '
        '<action android:name="android.intent.action.VIEW"/> '
        '<category android:name="android.intent.category.DEFAULT"/> '
        '<data android:scheme="content"/> '
        '<data android:scheme="file"/> ',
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
