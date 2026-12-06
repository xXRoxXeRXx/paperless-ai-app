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

void main() {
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
