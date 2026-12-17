import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _kotlin =
    'packages/paperless_device/android/src/main/kotlin/io/github/'
    'xxroxxerxx/paperless_device';

void main() {
  test('the background run reaches the device through the paperless_device '
      'plugin, which WorkManager\'s background engine registers too', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final plugin = File('packages/paperless_device/pubspec.yaml')
        .readAsStringSync();
    final registrant = File('$_kotlin/PaperlessDevicePlugin.kt')
        .readAsStringSync();
    final activity = File(
      'android/app/src/main/kotlin/io/github/xxroxxerxx/paperless_ai/'
      'MainActivity.kt',
    ).readAsStringSync();

    expect(pubspec, contains('path: packages/paperless_device'));
    expect(pubspec, contains('workmanager:'));
    expect(plugin, contains('pluginClass: PaperlessDevicePlugin'));
    expect(
      registrant,
      contains('DeviceStateChannel(context).register(messenger)'),
    );
    expect(registrant, contains('TrustStoreChannel.register(messenger)'));
    expect(registrant, contains('FolderAccessChannel(context)'));
    // Only the app's engine has MainActivity: nothing the background run
    // needs may live there.
    expect(activity, isNot(contains('paperless_ai/folder_access')));
    expect(activity, isNot(contains('paperless_ai/trust_store')));
    expect(activity, isNot(contains('paperless_ai/device_state')));
  });

  test('the plugin tells metered networks, battery optimisation and the '
      'device name, and opens the battery settings, without asking for more '
      'access', () {
    final channel = File('$_kotlin/DeviceStateChannel.kt').readAsStringSync();
    final manifest = File(
      'packages/paperless_device/android/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    final appManifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();

    expect(channel, contains('"paperless_ai/device_state"'));
    for (final method in [
      'isMeteredNetwork',
      'isBatteryOptimized',
      'openBatteryOptimizationSettings',
      'deviceName',
    ]) {
      expect(channel, contains('"$method" ->'));
    }
    // The name the user gave the device, which needs no permission.
    expect(channel, contains('Settings.Global.DEVICE_NAME'));
    expect(channel, isNot(contains('BLUETOOTH')));
    expect(channel, contains('ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS'));
    // The list setting needs no permission; asking to be exempted directly
    // would need REQUEST_IGNORE_BATTERY_OPTIMIZATIONS.
    expect(channel, isNot(contains('ACTION_REQUEST_IGNORE_BATTERY')));
    expect(manifest, contains('android.permission.ACCESS_NETWORK_STATE'));
    for (final text in [manifest, appManifest]) {
      expect(text, isNot(contains('REQUEST_IGNORE_BATTERY_OPTIMIZATIONS')));
      expect(text, isNot(contains('MANAGE_EXTERNAL_STORAGE')));
    }
  });

  test('the app hands WorkManager the background entry point on Android, '
      'kept in release builds', () {
    final main = File('lib/main.dart').readAsStringSync();
    final callback = File(
      'lib/features/watched_folders/background/watched_folder_callback.dart',
    ).readAsStringSync();

    expect(main, contains('Platform.isAndroid'));
    expect(
      main,
      contains('Workmanager().initialize(watchedFolderCallbackDispatcher)'),
    );
    expect(
      callback,
      contains(
        "@pragma('vm:entry-point')\nvoid watchedFolderCallbackDispatcher()",
      ),
    );
  });
}
