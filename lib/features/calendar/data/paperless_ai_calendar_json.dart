import '../../../core/clock/iso_day.dart';
import 'calendar_event.dart';

// How the Paperless-AI API writes Calendar dates. Only the
// `CalendarRepository` uses this; the model knows nothing of the wire format.

/// One entry of `GET /api/calendar`; null when [json] is not one.
CalendarEvent? parsePaperlessAiCalendarEvent(Object? json) {
  if (json is! Map) return null;
  final id = json['id'];
  final documentId = json['documentId'];
  final title = json['title'];
  final day = tryParseIsoDay(json['date']);
  if (id is! int || documentId is! int || title is! String || day == null) {
    return null;
  }
  final time = json['time'];
  final documentTitle = json['documentTitle'];
  return CalendarEvent(
    id: id,
    documentId: documentId,
    title: title,
    day: day,
    kind: _kind(json['kind']),
    time: time is String && time.isNotEmpty ? time : null,
    documentTitle: documentTitle is String && documentTitle.isNotEmpty
        ? documentTitle
        : null,
  );
}

CalendarEventKind _kind(Object? value) => switch (value) {
  'appointment' => CalendarEventKind.appointment,
  'due' => CalendarEventKind.due,
  'deadline' => CalendarEventKind.deadline,
  'expiry' => CalendarEventKind.expiry,
  _ => CalendarEventKind.other,
};
