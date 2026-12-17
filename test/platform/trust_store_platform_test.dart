import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android hands Dart the user-installed CA certificates', () {
    const kotlin =
        'packages/paperless_device/android/src/main/kotlin/io/github/'
        'xxroxxerxx/paperless_device';
    final channel = File('$kotlin/TrustStoreChannel.kt').readAsStringSync();
    final plugin = File('$kotlin/PaperlessDevicePlugin.kt').readAsStringSync();

    // Registered by the plugin, so the background engine has it too.
    expect(plugin, contains('TrustStoreChannel.register(messenger)'));
    expect(channel, contains('"paperless_ai/trust_store"'));
    expect(channel, contains('"userCertificates"'));
    expect(channel, contains('KeyStore.getInstance("AndroidCAStore")'));
    expect(channel, contains('startsWith("user:")'));
  });
}
