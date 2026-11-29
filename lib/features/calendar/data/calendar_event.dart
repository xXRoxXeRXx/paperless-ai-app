import '../../../core/clock/iso_day.dart';

/// What kind of date a [CalendarEvent] is.
enum CalendarEventKind {
  appointment,

  /// A payment is due.
  due,
  deadline,

  /// Something runs out, such as a contract or an ID card.
  expiry,
  other;

  static CalendarEventKind parse(Object? value) => switch (value) {
    'appointment' => appointment,
    'due' => due,
    'deadline' => deadline,
    'expiry' => expiry,
    _ => other,
  };
}

/// One date the Instance found in a Document: an appointment, a due date
/// or a deadline. One entry of `GET /api/calendar`.
class CalendarEvent {
  const CalendarEvent({
    required this.id,
    required this.documentId,
    required this.title,
    required this.day,
    required this.kind,
    this.documentTitle,
    this.time,
  });

  /// Returns null when [json] is not a calendar entry.
  static CalendarEvent? tryParse(Object? json) {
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
      kind: CalendarEventKind.parse(json['kind']),
      time: time is String && time.isNotEmpty ? time : null,
      documentTitle: documentTitle is String && documentTitle.isNotEmpty
          ? documentTitle
          : null,
    );
  }

  final int id;
  final int documentId;

  /// Null when the Document has no title.
  final String? documentTitle;
  final String title;

  /// The calendar day, as a local date at midnight.
  final DateTime day;

  /// `HH:MM`; null for an all-day date.
  final String? time;
  final CalendarEventKind kind;

  /// Whether this date lies on [today] or later (the time of day of
  /// [today] does not matter).
  bool isUpcoming(DateTime today) =>
      !day.isBefore(DateTime(today.year, today.month, today.day));
}

/// Orders dates by day, then all-day dates before timed ones, then by time.
int compareCalendarEvents(CalendarEvent a, CalendarEvent b) {
  final byDay = a.day.compareTo(b.day);
  if (byDay != 0) return byDay;
  return (a.time ?? '').compareTo(b.time ?? '');
}

/// `YYYY-MM-DD` of the local date [day].
String calendarDayParameter(DateTime day) => formatIsoDay(day);
