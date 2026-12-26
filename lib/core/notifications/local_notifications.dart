import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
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
  /// Shows a notification about a file another app changed through the
  /// file picker, which has no screen of the app to say it on. A later one
  /// replaces it. [channelName] names its channel in the system's
  /// notification settings. False when notifications are not allowed.
  Future<bool> showProviderAlert({
    required String channelName,
    required String title,
    required String body,
  });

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

  /// Shows, or updates, the silent notification with a progress bar while
  /// files from Watched Folders are uploaded: [body] says how many files
  /// are sent, [fraction] how much of the work (0 to 1). It names no file,
  /// as the app lock asks. [channelName] names it in the system's notification settings.
  Future<void> showUploadProgress({
    required String channelName,
    required String title,
    required String body,
    required double fraction,
  });

  /// Takes the upload progress notification away.
  Future<void> hideUploadProgress();

  /// Shows a notification that a Watched Folder stopped syncing, such as
  /// one that is no longer reachable. A later one with the same [id]
  /// replaces it. [channelName] names their channel in the system's
  /// notification settings.
  Future<void> showWatchedFolderAlert({
    required int id,
    required String channelName,
    required String title,
    required String body,
  });
}

/// [LocalNotifications] with the system's notifications (Android
/// notification manager, iOS user notifications).
class DeviceLocalNotifications implements LocalNotifications {
  DeviceLocalNotifications({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const _channelId = 'calendar_reminders';
  static const _uploadChannelId = 'watched_folder_uploads';
  static const _alertChannelId = 'watched_folder_alerts';
  static const _providerChannelId = 'documents_provider';

  /// Far from the Reminders' ids, which count up from 0.
  static const _uploadProgressId = 0x7fff0000;
  static const _providerAlertId = 0x7fff0001;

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
    try {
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
    } on PlatformException {
      // Another permission request is open (permissionRequestInProgress):
      // not allowed for now; the user answers the open one.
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

  @override
  Future<void> showUploadProgress({
    required String channelName,
    required String title,
    required String body,
    required double fraction,
  }) async {
    await _initialize();
    await _plugin.show(
      id: _uploadProgressId,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _uploadChannelId,
          channelName,
          importance: Importance.low,
          priority: Priority.low,
          ongoing: true,
          onlyAlertOnce: true,
          silent: true,
          showProgress: true,
          maxProgress: 100,
          progress: (fraction.clamp(0, 1) * 100).round(),
          channelShowBadge: false,
        ),
      ),
    );
  }

  @override
  Future<void> hideUploadProgress() async {
    await _initialize();
    await _plugin.cancel(id: _uploadProgressId);
  }

  @override
  Future<void> showWatchedFolderAlert({
    required int id,
    required String channelName,
    required String title,
    required String body,
  }) async {
    await _initialize();
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(_alertChannelId, channelName),
      ),
    );
  }

  @override
  Future<bool> showProviderAlert({
    required String channelName,
    required String title,
    required String body,
  }) async {
    await _initialize();
    final allowed = await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.areNotificationsEnabled();
    if (allowed == false) return false;
    await _plugin.show(
      id: _providerAlertId,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(_providerChannelId, channelName),
      ),
    );
    return true;
  }
}

/// The app's [LocalNotifications]. Override in tests with a fake.
final localNotificationsProvider = Provider<LocalNotifications>(
  (ref) => DeviceLocalNotifications(),
);
