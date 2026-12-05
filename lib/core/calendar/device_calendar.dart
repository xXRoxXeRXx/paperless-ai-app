import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Event details handed to the device's calendar app.
class DeviceCalendarEvent {
  const DeviceCalendarEvent({
    required this.title,
    required this.description,
    required this.start,
    required this.end,
    required this.allDay,
  });

  final String title;
  final String description;

  /// Start timestamp. For [allDay] events this is UTC midnight of the day.
  final DateTime start;

  /// Exclusive end timestamp. For [allDay] events this is UTC midnight of the
  /// following day.
  final DateTime end;
  final bool allDay;
}

/// Hands a date directly to the device's calendar app (device seam).
abstract interface class DeviceCalendar {
  /// Opens the device's calendar editor pre-filled with [event].
  ///
  /// Returns `true` when the platform handled the event natively, or `false`
  /// when the platform has no native insert flow and the caller should fall
  /// back to sharing an `.ics` file. Throws when launching the calendar app
  /// failed (for example, no calendar app is installed on Android).
  Future<bool> addEvent(DeviceCalendarEvent event);
}

/// [DeviceCalendar] backed by Android's `CalendarContract` insert intent.
///
/// On Android, sharing an `.ics` file through the share sheet rarely lists
/// calendar apps because Google Calendar and most Android calendar apps do not
/// handle `ACTION_SEND` for `text/calendar`. Opening `Intent.ACTION_INSERT`
/// with `CalendarContract.Events.CONTENT_URI` via the `paperless_ai/calendar`
/// channel in MainActivity.kt opens the user's calendar app directly on the
/// new-event editor without requiring any calendar permission.
///
/// On iOS and other platforms, returns `false` so the caller shares an `.ics`
/// file through the system share sheet.
class DeviceCalendarChannel implements DeviceCalendar {
  const DeviceCalendarChannel();

  static const _channel = MethodChannel('paperless_ai/calendar');

  @override
  Future<bool> addEvent(DeviceCalendarEvent event) async {
    if (defaultTargetPlatform != TargetPlatform.android) return false;
    final added = await _channel.invokeMethod<bool>('addEvent', {
      'title': event.title,
      'description': event.description,
      'beginTime': event.start.millisecondsSinceEpoch,
      'endTime': event.end.millisecondsSinceEpoch,
      'allDay': event.allDay,
    });
    return added ?? false;
  }
}

/// The app's [DeviceCalendar]. Override in tests with a fake.
final deviceCalendarProvider = Provider<DeviceCalendar>(
  (ref) => const DeviceCalendarChannel(),
);
