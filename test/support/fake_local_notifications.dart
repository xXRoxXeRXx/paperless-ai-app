import 'dart:async';
import 'dart:math';

import 'package:paperless_ai/core/notifications/local_notifications.dart';

/// The notifications the device keeps scheduled for the app, and hands
/// back when tapped (device seam).
class FakeLocalNotifications implements LocalNotifications {
  /// [launchedWith] stands for the payload of the notification that
  /// started the app; it is handed out as soon as the app listens.
  FakeLocalNotifications({this.launchedWith, this.allowed = true});

  String? launchedWith;

  /// Whether the user allows the app's notifications when asked.
  bool allowed;

  /// How often the app asked to allow notifications.
  int permissionRequests = 0;

  /// The notifications waiting to be shown, as the device keeps them.
  List<ScheduledNotification> scheduled = const [];

  /// The channel name the app last scheduled under.
  String? channelName;

  /// When set, scheduling throws this.
  Object? failure;

  /// When set, the next scheduling run takes effect only once it
  /// completes, like a slow device.
  Completer<void>? holdNext;

  /// The most scheduling runs that were in progress at once.
  int mostRunsAtOnce = 0;
  var _runs = 0;

  void Function(String? payload)? _onOpen;

  /// Simulates the user tapping a notification carrying [payload] while
  /// the app runs (or is in the background).
  void tap(String? payload) => _onOpen!(payload);

  @override
  void listen(void Function(String? payload) onOpen) {
    _onOpen = onOpen;
    final initial = launchedWith;
    launchedWith = null;
    if (initial != null) onOpen(initial);
  }

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return allowed;
  }

  @override
  Future<void> replaceScheduled(
    List<ScheduledNotification> notifications, {
    required String channelName,
  }) async {
    final hold = holdNext;
    holdNext = null;
    mostRunsAtOnce = max(mostRunsAtOnce, ++_runs);
    try {
      await hold?.future;
      if (failure != null) throw failure!;
      scheduled = List.unmodifiable(notifications);
      this.channelName = channelName;
    } finally {
      _runs--;
    }
  }

  /// The upload progress notification shown now; null when none is.
  ({String channelName, String title, String body, double fraction})?
  uploadProgress;

  /// Every upload progress the notification showed, in order.
  final uploadProgressShown =
      <({String channelName, String title, String body, double fraction})>[];

  @override
  Future<void> showUploadProgress({
    required String channelName,
    required String title,
    required String body,
    required double fraction,
  }) async {
    final shown = (
      channelName: channelName,
      title: title,
      body: body,
      fraction: fraction,
    );
    uploadProgress = shown;
    uploadProgressShown.add(shown);
  }

  @override
  Future<void> hideUploadProgress() async => uploadProgress = null;

  /// Every alert about a file another app changed, in order.
  final providerAlerts = <({String channelName, String title, String body})>[];

  @override
  Future<bool> showProviderAlert({
    required String channelName,
    required String title,
    required String body,
  }) async {
    if (!allowed) return false;
    providerAlerts.add((channelName: channelName, title: title, body: body));
    return true;
  }

  /// Every Watched Folder alert shown, in order.
  final watchedFolderAlerts =
      <({int id, String channelName, String title, String body})>[];

  @override
  Future<void> showWatchedFolderAlert({
    required int id,
    required String channelName,
    required String title,
    required String body,
  }) async => watchedFolderAlerts.add((
    id: id,
    channelName: channelName,
    title: title,
    body: body,
  ));
}
