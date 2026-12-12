import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android hands Dart the user-installed CA certificates', () {
    final activity = File(
      'android/app/src/main/kotlin/io/github/xxroxxerxx/paperless_ai/'
      'MainActivity.kt',
    ).readAsStringSync();

    expect(activity, contains('registerTrustStoreChannel(flutterEngine)'));
    expect(activity, contains('"paperless_ai/trust_store"'));
    expect(activity, contains('"userCertificates"'));
    expect(activity, contains('KeyStore.getInstance("AndroidCAStore")'));
    expect(activity, contains('startsWith("user:")'));
  });
}
