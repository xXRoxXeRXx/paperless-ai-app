import 'package:paperless_ai/core/calendar/device_calendar.dart';

/// In-memory [DeviceCalendar] for tests.
class FakeDeviceCalendar implements DeviceCalendar {
  FakeDeviceCalendar({this.handled = true});

  /// Whether [addEvent] claims the platform handled the event natively.
  bool handled;

  /// When set, [addEvent] throws this instead of recording the event.
  Object? error;

  final List<DeviceCalendarEvent> added = [];

  @override
  Future<bool> addEvent(DeviceCalendarEvent event) async {
    if (error case final err?) throw err;
    if (!handled) return false;
    added.add(event);
    return true;
  }
}
