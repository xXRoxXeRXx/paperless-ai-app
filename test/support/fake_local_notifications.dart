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
    if (failure != null) throw failure!;
    scheduled = List.unmodifiable(notifications);
    this.channelName = channelName;
  }
}
