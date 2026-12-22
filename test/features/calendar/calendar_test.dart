import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/widgets/app_button_group.dart';
import 'package:paperless_ai/features/calendar/data/calendar_event.dart';
import 'package:paperless_ai/features/calendar/presentation/calendar_screen.dart';

import '../../support/app_shell.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_device_calendar.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_share_service.dart';
import '../../support/test_app.dart';

/// Friday, 27 November 2026, in the morning.
final _now = DateTime(2026, 11, 27, 8, 30);

/// An Instance that finds dates in Documents, with dates on both sides of
/// [_now].
FakeInstance _calendarInstance() =>
    FakeInstance(calendarEnabled: true)
      ..calendarEvents = const [
        FakeCalendarEvent(1, title: 'Old dentist', date: '2026-10-02'),
        FakeCalendarEvent(2, title: 'Water bill due', date: '2026-11-26'),
        FakeCalendarEvent(
          3,
          title: 'Car inspection',
          date: '2026-11-27',
          time: '09:30',
          kind: 'appointment',
          documentId: 7,
          documentTitle: 'Garage letter',
        ),
        FakeCalendarEvent(4, title: 'Rent due', date: '2026-11-28'),
        FakeCalendarEvent(5, title: 'Notice period ends', date: '2026-12-15'),
        FakeCalendarEvent(6, title: 'Passport expires', date: '2027-03-01'),
      ];

Future<void> _startConnected(
  WidgetTester tester,
  FakeInstance instance, {
  Locale locale = const Locale('en'),
  FakeDeviceCalendar? deviceCalendar,
  FakeShareService? share,
}) => pumpTestApp(
  tester,
  locale: locale,
  now: _now,
  instance: instance,
  store: FakeCredentialStore(fakeInstanceCredentials),
  deviceCalendar: deviceCalendar,
  share: share,
);

/// The [action] button beside the Overview heading [heading].
Finder _beside(String heading, String action) => find.descendant(
  of: find.ancestor(of: find.text(heading), matching: find.byType(Row)).first,
  matching: find.text(action),
);

Future<void> _openCalendar(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.text('Upcoming'),
    100,
    scrollable: overviewList,
  );
  await tester.pumpAndSettle();
  await tester.tap(_beside('Upcoming', 'See all'));
  await tester.pumpAndSettle();
}

void main() {
  group('Overview', () {
    testWidgets('shows the next three dates from today on, above the '
        'recent documents', (tester) async {
      await _startConnected(tester, _calendarInstance());

      await tester.scrollUntilVisible(
        find.text('Recent documents'),
        100,
        scrollable: overviewList,
      );
      await tester.pumpAndSettle();

      final car = find.text('Car inspection');
      final rent = find.text('Rent due');
      final notice = find.text('Notice period ends');
      for (final finder in [car, rent, notice]) {
        expect(finder, findsOneWidget);
      }
      expect(find.text('Water bill due'), findsNothing);
      expect(find.text('Passport expires'), findsNothing);
      expect(tester.getTopLeft(car).dy, lessThan(tester.getTopLeft(rent).dy));
      expect(
        tester.getTopLeft(rent).dy,
        lessThan(tester.getTopLeft(notice).dy),
      );
      expect(
        tester.getTopLeft(find.text('Upcoming')).dy,
        lessThan(tester.getTopLeft(find.text('Recent documents')).dy),
      );
    });

    testWidgets('each date says how far away it is, its kind and its '
        'Document', (tester) async {
      await _startConnected(tester, _calendarInstance());
      await tester.scrollUntilVisible(
        find.text('Notice period ends'),
        100,
        scrollable: overviewList,
      );
      await tester.pumpAndSettle();

      expect(find.text('Today · 09:30'), findsOneWidget);
      expect(find.text('Appointment · Garage letter'), findsOneWidget);
      expect(find.text('Tomorrow'), findsOneWidget);
      expect(find.text('in 18 days'), findsOneWidget);
      expect(find.text('Payment · Invoice ACME 2026-10'), findsNWidgets(2));
    });

    testWidgets('asks the Instance only for dates from today on', (
      tester,
    ) async {
      final instance = _calendarInstance();
      await _startConnected(tester, instance);
      await tester.pumpAndSettle();

      final calendarRequests = instance.requests.where(
        (r) => r.uri.path == '/api/calendar',
      );
      expect(calendarRequests, isNotEmpty);
      expect(calendarRequests.first.uri.queryParameters['from'], '2026-11-27');
    });

    testWidgets('tapping a date opens its Document', (tester) async {
      final instance = _calendarInstance()
        ..documents = const [FakeDocument(7, title: 'Garage letter')];
      await _startConnected(tester, instance);
      await tester.scrollUntilVisible(
        find.text('Car inspection'),
        100,
        scrollable: overviewList,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Car inspection'));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Details'), findsOneWidget);
      expect(
        instance.requests.where((r) => r.uri.path == '/api/documents/7'),
        isNotEmpty,
      );
    });

    testWidgets('says so when no date lies ahead', (tester) async {
      final instance = FakeInstance(calendarEnabled: true)
        ..calendarEvents = const [
          FakeCalendarEvent(1, title: 'Old dentist', date: '2026-10-02'),
        ];
      await _startConnected(tester, instance);

      await tester.scrollUntilVisible(
        find.text('No upcoming dates.'),
        100,
        scrollable: overviewList,
      );
      expect(find.text('Old dentist'), findsNothing);
    });

    testWidgets('dates that could not load can be tried again', (tester) async {
      final instance = _calendarInstance()
        ..failRequest = (request) =>
            request.uri.path == '/api/calendar' ? 500 : null;
      await _startConnected(tester, instance);

      final failed = find.text('Could not load the upcoming dates.');
      await tester.scrollUntilVisible(failed, 100, scrollable: overviewList);
      await tester.pumpAndSettle();

      instance.failRequest = null;
      await tester.tap(
        find.descendant(
          of: find.ancestor(of: failed, matching: find.byType(Row)).first,
          matching: find.text('Try again'),
        ),
      );
      await tester.pumpAndSettle();

      expect(failed, findsNothing);
      expect(find.text('Car inspection'), findsOneWidget);
    });

    testWidgets('are left out when the Instance does not look for dates', (
      tester,
    ) async {
      final instance = _calendarInstance()..calendarEnabled = false;
      await _startConnected(tester, instance);

      await tester.scrollUntilVisible(
        find.text('Recent documents'),
        100,
        scrollable: overviewList,
      );
      expect(find.text('Upcoming'), findsNothing);
      expect(
        instance.requests.where((r) => r.uri.path == '/api/calendar'),
        isEmpty,
      );
    });

    testWidgets('are left out for a key without read permission', (
      tester,
    ) async {
      final instance = _calendarInstance();
      instance.keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'chat'});
      await _startConnected(tester, instance);

      await tester.scrollUntilVisible(
        find.text('Recent chats'),
        100,
        scrollable: overviewList,
      );
      expect(find.text('Upcoming'), findsNothing);
    });
  });

  group('Calendar page', () {
    testWidgets('"See all" opens the Calendar with every upcoming date '
        'under its month', (tester) async {
      await _startConnected(tester, _calendarInstance());
      await _openCalendar(tester);

      expect(find.byType(CalendarScreen), findsOneWidget);
      expect(find.widgetWithText(AppBar, 'Calendar'), findsOneWidget);
      expect(find.byType(AppButtonGroup<CalendarRange>), findsOneWidget);
      expect(
        find.text(
          'Appointments, due dates and deadlines found in your documents.',
        ),
        findsOneWidget,
      );
      for (final title in [
        'Car inspection',
        'Rent due',
        'Notice period ends',
      ]) {
        expect(find.text(title), findsOneWidget);
      }
      expect(find.text('November 2026'), findsOneWidget);
      expect(find.text('December 2026'), findsOneWidget);
      expect(find.text('Water bill due'), findsNothing);

      await tester.scrollUntilVisible(
        find.text('Passport expires'),
        100,
        scrollable: find
            .descendant(
              of: find.byType(CalendarScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('March 2027'), findsOneWidget);
    });

    testWidgets('Past lists the earlier dates, latest first', (tester) async {
      await _startConnected(tester, _calendarInstance());
      await _openCalendar(tester);

      await tester.tap(find.text('Past'));
      await tester.pumpAndSettle();

      final water = find.text('Water bill due');
      final dentist = find.text('Old dentist');
      expect(water, findsOneWidget);
      expect(dentist, findsOneWidget);
      expect(find.text('Car inspection'), findsNothing);
      expect(
        tester.getTopLeft(water).dy,
        lessThan(tester.getTopLeft(dentist).dy),
      );
      expect(find.text('Yesterday'), findsOneWidget);
      expect(find.text('October 2026'), findsOneWidget);
    });

    testWidgets('says so when there are no dates', (tester) async {
      final instance = FakeInstance(calendarEnabled: true);
      await _startConnected(tester, instance);
      await _openCalendar(tester);

      expect(find.text('No upcoming dates'), findsOneWidget);
      await tester.tap(find.text('Past'));
      await tester.pumpAndSettle();
      expect(find.text('No past dates'), findsOneWidget);
    });

    testWidgets('says so when the Instance has calendar switched off', (
      tester,
    ) async {
      final instance = _calendarInstance()..calendarEnabled = false;
      await _startConnected(tester, instance);
      await openFromNavigationMenu(tester, 'Calendar');

      expect(find.text('Not available'), findsOneWidget);
      expect(
        find.text('Calendar is switched off on this Instance.'),
        findsOneWidget,
      );
      expect(
        instance.requests.where((r) => r.uri.path == '/api/calendar'),
        isEmpty,
      );
    });

    testWidgets('says so for a key without read permission', (tester) async {
      final instance = _calendarInstance();
      instance.keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'chat'});
      await _startConnected(tester, instance);
      await openFromNavigationMenu(tester, 'Calendar');

      expect(find.text('Not available'), findsOneWidget);
      expect(
        find.text('Your API Key lacks the read permission.'),
        findsOneWidget,
      );
      expect(
        instance.requests.where((r) => r.uri.path == '/api/calendar'),
        isEmpty,
      );
    });

    testWidgets('Add to calendar uses the native calendar intent when '
        'supported', (tester) async {
      final deviceCalendar = FakeDeviceCalendar(handled: true);
      final share = FakeShareService();
      await _startConnected(
        tester,
        _calendarInstance(),
        deviceCalendar: deviceCalendar,
        share: share,
      );
      await _openCalendar(tester);

      final buttons = find.byTooltip('Add to calendar');
      await tester.tap(buttons.first);
      await tester.pumpAndSettle();

      expect(share.shared, isEmpty);
      expect(deviceCalendar.added, hasLength(1));
      final timed = deviceCalendar.added.single;
      expect(timed.title, 'Car inspection');
      expect(timed.description, 'From the Document: Garage letter');
      expect(timed.allDay, isFalse);
      expect(timed.start, DateTime(2026, 11, 27, 9, 30));
      expect(timed.end, DateTime(2026, 11, 27, 10, 30));

      await tester.tap(buttons.at(1));
      await tester.pumpAndSettle();

      expect(deviceCalendar.added, hasLength(2));
      final allDay = deviceCalendar.added.last;
      expect(allDay.title, 'Rent due');
      expect(allDay.allDay, isTrue);
      expect(allDay.start, DateTime.utc(2026, 11, 28));
      expect(allDay.end, DateTime.utc(2026, 11, 29));
    });

    testWidgets('Add to calendar falls back to sharing an .ics file when the '
        'platform has no native insert', (tester) async {
      final deviceCalendar = FakeDeviceCalendar(handled: false);
      final share = FakeShareService();
      await _startConnected(
        tester,
        _calendarInstance(),
        deviceCalendar: deviceCalendar,
        share: share,
      );
      await _openCalendar(tester);

      await tester.tap(find.byTooltip('Add to calendar').first);
      await tester.pumpAndSettle();

      expect(deviceCalendar.added, isEmpty);
      expect(share.shared, hasLength(1));
      expect(share.shared.single.name, 'Car inspection.ics');
      expect(share.shared.single.mimeType, 'text/calendar');
    });

    testWidgets('Add to calendar shows an error when no calendar app is '
        'available', (tester) async {
      final deviceCalendar = FakeDeviceCalendar()
        ..error = StateError('No calendar app');
      await _startConnected(
        tester,
        _calendarInstance(),
        deviceCalendar: deviceCalendar,
      );
      await _openCalendar(tester);

      await tester.tap(find.byTooltip('Add to calendar').first);
      await tester.pumpAndSettle();

      expect(
        find.text('Could not hand the date to a calendar app'),
        findsOneWidget,
      );
    });
  });

  testWidgets('German: the Overview section and the Calendar are '
      'translated', (tester) async {
    await _startConnected(
      tester,
      _calendarInstance(),
      locale: const Locale('de'),
    );

    await tester.scrollUntilVisible(
      find.text('Neueste Dokumente'),
      100,
      scrollable: overviewList,
    );
    await tester.pumpAndSettle();
    expect(find.text('Anstehend'), findsOneWidget);
    expect(find.text('Heute · 09:30'), findsOneWidget);
    expect(find.text('Termin · Garage letter'), findsOneWidget);
    expect(find.text('Morgen'), findsOneWidget);
    expect(find.text('in 18 Tagen'), findsOneWidget);

    final seeAll = _beside('Anstehend', 'Alle anzeigen');
    await tester.ensureVisible(seeAll);
    await tester.pumpAndSettle();
    await tester.tap(seeAll);
    await tester.pumpAndSettle();
    expect(find.byType(CalendarScreen), findsOneWidget);
    expect(find.widgetWithText(AppBar, 'Kalender'), findsOneWidget);
    expect(
      find.text('Termine, Fälligkeiten und Fristen aus deinen Dokumenten.'),
      findsOneWidget,
    );
    expect(find.text('Vergangen'), findsOneWidget);
  });

  group('CalendarEvent.tryParse', () {
    test('reads an entry of GET /api/calendar', () {
      final event = CalendarEvent.tryParse({
        'id': 3,
        'documentId': 7,
        'documentTitle': 'Garage letter',
        'url': 'https://paperless.example/documents/7',
        'title': 'Car inspection',
        'date': '2026-11-27',
        'time': '09:30',
        'kind': 'appointment',
        'dismissed': false,
      })!;
      expect(event.day, DateTime(2026, 11, 27));
      expect(event.time, '09:30');
      expect(event.kind, CalendarEventKind.appointment);
      expect(event.documentTitle, 'Garage letter');
    });

    test('an unknown kind becomes other; a malformed date drops the '
        'entry', () {
      final base = {
        'id': 1,
        'documentId': 2,
        'title': 'Something',
        'date': '2026-01-05',
        'time': null,
        'kind': 'birthday',
      };
      expect(CalendarEvent.tryParse(base)!.kind, CalendarEventKind.other);
      expect(CalendarEvent.tryParse({...base, 'date': '05.01.2026'}), isNull);
      expect(CalendarEvent.tryParse('nope'), isNull);
    });
  });
}
