part of '../fake_instance.dart';

/// One date `GET /api/calendar` of a [FakeInstance] lists.
class FakeCalendarEvent {
  const FakeCalendarEvent(
    this.id, {
    required this.title,
    required this.date,
    this.documentId = 42,
    this.documentTitle = 'Invoice ACME 2026-10',
    this.time,
    this.kind = 'due',
  });

  final int id;
  final String title;

  /// `YYYY-MM-DD`.
  final String date;
  final int documentId;
  final String? documentTitle;

  /// `HH:MM` or null for all day.
  final String? time;

  /// `appointment`, `due`, `deadline`, `expiry` or `other`.
  final String kind;
}

/// The dates the Instance found in Documents. Whether it looks for them is
/// [FakeInstance.calendarEnabled].
mixin _Calendar on _FakeInstanceBase {
  /// The dates `GET /api/calendar` lists, filtered by `from` and `to`
  /// and sorted by day like the real Instance.
  List<FakeCalendarEvent> calendarEvents = const [];
}

final _calendarRoutes = [
  _Route('GET', r'/api/calendar', 'read', (fake, options, _) {
    final query = options.uri.queryParameters;
    final from = query['from'];
    final to = query['to'];
    final events =
        fake.calendarEvents
            .where(
              (e) =>
                  (from == null || e.date.compareTo(from) >= 0) &&
                  (to == null || e.date.compareTo(to) <= 0),
            )
            .toList()
          ..sort((a, b) => a.date.compareTo(b.date));
    return _json(200, {
      'enabled': fake.calendarEnabled,
      'events': [
        for (final e in events)
          {
            'id': e.id,
            'documentId': e.documentId,
            'documentTitle': e.documentTitle,
            'url': 'https://paperless.example/documents/${e.documentId}',
            'title': e.title,
            'date': e.date,
            'time': e.time,
            'kind': e.kind,
            'dismissed': false,
          },
      ],
      'scannedDocuments': 0,
      'scan': {
        'running': false,
        'done': 0,
        'total': 0,
        'found': 0,
        'failed': 0,
        'error': null,
      },
    });
  }),
];
