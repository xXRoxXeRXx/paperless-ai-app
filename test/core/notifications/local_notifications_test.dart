import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/notifications/local_notifications.dart';

/// A notifications plugin whose first initialization fails.
class _FailsFirstInit extends Fake implements FlutterLocalNotificationsPlugin {
  var initializations = 0;

  @override
  Future<bool?> initialize({
    required InitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback?
    onDidReceiveBackgroundNotificationResponse,
  }) async {
    if (++initializations == 1) throw StateError('not ready');
    return true;
  }

  @override
  T? resolvePlatformSpecificImplementation<
    T extends FlutterLocalNotificationsPlatform
  >() => null;
}

/// The Android side of the plugin while another permission request is
/// open.
class _RequestInProgress extends Fake
    implements AndroidFlutterLocalNotificationsPlugin {
  @override
  Future<bool?> requestNotificationsPermission() async =>
      throw PlatformException(
        code: 'permissionRequestInProgress',
        message: 'Another permission request is already in progress',
      );
}

/// A notifications plugin on Android whose permission request fails.
class _AndroidPlugin extends Fake implements FlutterLocalNotificationsPlugin {
  @override
  Future<bool?> initialize({
    required InitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback?
    onDidReceiveBackgroundNotificationResponse,
  }) async => true;

  @override
  T? resolvePlatformSpecificImplementation<
    T extends FlutterLocalNotificationsPlatform
  >() => T == AndroidFlutterLocalNotificationsPlugin
      ? _RequestInProgress() as T
      : null;
}

void main() {
  test('a permission request while another is open counts as not '
      'allowed instead of throwing', () async {
    final notifications = DeviceLocalNotifications(plugin: _AndroidPlugin());

    expect(await notifications.requestPermission(), isFalse);
  });

  test(
    'after a failed initialization, the next call initializes again',
    () async {
      final plugin = _FailsFirstInit();
      final notifications = DeviceLocalNotifications(plugin: plugin);

      await expectLater(notifications.requestPermission(), throwsStateError);
      expect(await notifications.requestPermission(), isFalse);

      expect(plugin.initializations, 2);
    },
  );
}
