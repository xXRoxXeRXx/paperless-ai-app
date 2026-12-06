import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import '../storage/serial_queue.dart';

/// One notification the device shows at [at] (local time), and hands
/// [payload] back when it is tapped.
@immutable
class ScheduledNotification {
  const ScheduledNotification({
    required this.at,
    required this.title,
    required this.body,
    required this.payload,
  });

  final DateTime at;
  final String title;
  final String body;
  final String payload;

  @override
  bool operator ==(Object other) =>
      other is ScheduledNotification &&
      other.at == at &&
      other.title == title &&
      other.body == body &&
      other.payload == payload;

  @override
  int get hashCode => Object.hash(at, title, body, payload);
}

/// Notifications the app schedules on the device itself; nothing goes
/// through a server (device seam).
abstract interface class LocalNotifications {
  /// Calls [onOpen] with the payload of each notification the user taps,
  /// the one that started the app included. Call once.
  void listen(void Function(String? payload) onOpen);

  /// Asks the user, if the system has not yet, to allow notifications.
  /// True when they are allowed.
  Future<bool> requestPermission();

  /// Replaces every notification still waiting to be shown with
  /// [notifications]. When empty, also takes away those already shown, so
  /// nothing stays on the lock screen after signing out or turning them
  /// off. [channelName] names them in the system's notification settings
  /// (Android).
  Future<void> replaceScheduled(
    List<ScheduledNotification> notifications, {
    required String channelName,
  });
}

/// [LocalNotifications] with the system's notifications (Android
/// notification manager, iOS user notifications).
class DeviceLocalNotifications implements LocalNotifications {
  DeviceLocalNotifications({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const _channelId = 'calendar_reminders';

  /// The monochrome Android status bar icon (`res/drawable`).
  static const _androidIcon = 'ic_notification';

  final FlutterLocalNotificationsPlugin _plugin;
  void Function(String? payload)? _onOpen;
  Future<void>? _ready;

  /// Replaces the scheduled notifications one call at a time: interleaved,
  /// an older call would overwrite entries of a newer one.
  final _replacing = SerialQueue();

  /// Initializes the plugin once; after a failure, the next call tries
  /// again instead of failing for good.
  Future<void> _initialize() => _ready ??= () async {
    try {
      await _initializePlugin();
    } on Object {
      _ready = null;
      rethrow;
    }
  }();

  Future<void> _initializePlugin() async {
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings(_androidIcon),
        // Asked for only when the user turns Reminders on.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (response) =>
          _onOpen?.call(response.payload),
    );
  }

  @override
  void listen(void Function(String? payload) onOpen) {
    _onOpen = onOpen;
    () async {
      await _initialize();
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch != null && launch.didNotificationLaunchApp) {
        onOpen(launch.notificationResponse?.payload);
      }
    }();
  }

  @override
  Future<bool> requestPermission() async {
    await _initialize();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return await android.requestNotificationsPermission() ?? false;
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios != null) {
      return await ios.requestPermissions(alert: true, sound: true) ?? false;
    }
    return false;
  }

  @override
  Future<void> replaceScheduled(
    List<ScheduledNotification> notifications, {
    required String channelName,
  }) => _replacing.run(
    () => _replaceScheduled(notifications, channelName: channelName),
  );

  Future<void> _replaceScheduled(
    List<ScheduledNotification> notifications, {
    required String channelName,
  }) async {
    await _initialize();
    if (notifications.isEmpty) return _plugin.cancelAll();
    await _plugin.cancelAllPendingNotifications();
    final details = NotificationDetails(
      android: AndroidNotificationDetails(_channelId, channelName),
      iOS: const DarwinNotificationDetails(),
    );
    for (final (index, notification) in notifications.indexed) {
      await _plugin.zonedSchedule(
        id: index,
        // In UTC, so no time zone database is needed: the device already
        // turned the local time into an instant.
        scheduledDate: tz.TZDateTime.from(notification.at.toUtc(), tz.UTC),
        notificationDetails: details,
        // Inexact alarms need no exact-alarm permission; a Reminder may
        // come some minutes late.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: notification.title,
        body: notification.body,
        payload: notification.payload,
      );
    }
  }
}

/// The app's [LocalNotifications]. Override in tests with a fake.
final localNotificationsProvider = Provider<LocalNotifications>(
  (ref) => DeviceLocalNotifications(),
);
