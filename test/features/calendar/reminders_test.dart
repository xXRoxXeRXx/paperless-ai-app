import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart' show RequestOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/account.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/lock/device_authenticator.dart';
import 'package:paperless_ai/core/notifications/local_notifications.dart';
import 'package:paperless_ai/features/app_lock/presentation/app_lock_controller.dart';
import 'package:paperless_ai/features/calendar/data/calendar_reminders.dart';
import 'package:paperless_ai/features/calendar/presentation/calendar_screen.dart';

import '../../support/app_shell.dart';
import '../../support/fake_app_lock.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_device_calendar.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_local_notifications.dart';
import '../../support/fake_preference_store.dart';
import '../../support/fake_share_service.dart';
import '../../support/test_app.dart';

/// Friday, 27 November 2026, in the morning.
final _now = DateTime(2026, 11, 27, 8, 30);

FakeInstance _calendarInstance() =>
    FakeInstance(calendarEnabled: true)
      ..calendarEvents = const [
        FakeCalendarEvent(1, title: 'Old dentist', date: '2026-10-02'),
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
        FakeCalendarEvent(
          5,
          title: 'Notice period ends',
          date: '2026-12-15',
          kind: 'deadline',
          documentId: 42,
          documentTitle: 'Contract',
        ),
      ];

Future<FakePreferenceStore> _remindersOn({
  int leadDays = 1,
  bool locked = false,
}) async {
  final store = locked ? await lockedPreferences() : FakePreferenceStore();
  await CalendarReminderSettings(
    enabled: true,
    leadDays: leadDays,
  ).write(store);
  return store;
}

Future<void> _start(
  WidgetTester tester, {
  FakeInstance? instance,
  FakeLocalNotifications? notifications,
  FakePreferenceStore? preferences,
  FakeShareService? share,
  FakeDeviceCalendar? deviceCalendar,
  FakeCredentialStore? store,
  bool locked = false,
}) => pumpTestApp(
  tester,
  locale: const Locale('en'),
  now: _now,
  instance: instance ?? _calendarInstance(),
  store: store ?? FakeCredentialStore(fakeInstanceCredentials),
  notifications: notifications,
  preferences: preferences,
  share: share,
  deviceCalendar: deviceCalendar,
  authenticator: locked ? FakeDeviceAuthenticator() : null,
);

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    100,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

List<(DateTime, String)> _whenAndTitle(FakeLocalNotifications n) => [
  for (final s in n.scheduled) (s.at, s.title),
];

const _prompt = AuthPrompt(
  reason: 'Unlock',
  signInTitle: 'Unlock',
  signInHint: 'Unlock',
  cancelButton: 'Cancel',
);

void main() {
  group('Settings', () {
    testWidgets('turning Reminders on asks to allow notifications and '
        'schedules a Reminder a day before each upcoming date', (tester) async {
      final notifications = FakeLocalNotifications();
      await _start(tester, notifications: notifications);
      expect(notifications.scheduled, isEmpty);

      await openSettings(tester);
      await _scrollTo(tester, find.text('Reminders'));
      await tester.tap(find.text('Reminders'));
      await tester.pumpAndSettle();

      expect(notifications.permissionRequests, 1);
      expect(notifications.channelName, 'Calendar reminders');
      // Car inspection's Reminder (yesterday) and the past date are left out.
      expect(_whenAndTitle(notifications), [
        (DateTime(2026, 11, 27, 9), 'Rent due'),
        (DateTime(2026, 12, 14, 9), 'Notice period ends'),
      ]);
      final notice = notifications.scheduled.last;
      expect(notice.body, 'Tomorrow · Deadline · Contract');
      expect(ReminderTarget.tryParse(notice.payload)?.documentId, 42);
    });

    testWidgets('when notifications are not allowed, Reminders stay off '
        'and say why', (tester) async {
      final notifications = FakeLocalNotifications(allowed: false);
      final preferences = FakePreferenceStore();
      await _start(
        tester,
        notifications: notifications,
        preferences: preferences,
      );

      await openSettings(tester);
      await _scrollTo(tester, find.text('Reminders'));
      await tester.tap(find.text('Reminders'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Notifications are turned off'),
        findsOneWidget,
      );
      expect(notifications.scheduled, isEmpty);
      expect(
        (await CalendarReminderSettings.read(preferences)).enabled,
        isFalse,
      );
    });

    testWidgets('a longer lead time moves the Reminders earlier', (
      tester,
    ) async {
      final notifications = FakeLocalNotifications();
      await _start(
        tester,
        notifications: notifications,
        preferences: await _remindersOn(),
      );

      await openSettings(tester);
      await _scrollTo(tester, find.byTooltip('Change when Reminders come'));
      await tester.tap(find.byTooltip('Change when Reminders come'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('7 days before').last);
      await tester.pumpAndSettle();

      expect(_whenAndTitle(notifications), [
        (DateTime(2026, 12, 8, 9), 'Notice period ends'),
      ]);
    });

    testWidgets('turning Reminders off removes them', (tester) async {
      final notifications = FakeLocalNotifications();
      await _start(
        tester,
        notifications: notifications,
        preferences: await _remindersOn(),
      );
      expect(notifications.scheduled, hasLength(2));

      await openSettings(tester);
      await _scrollTo(tester, find.text('Reminders'));
      await tester.tap(find.text('Reminders'));
      await tester.pumpAndSettle();

      expect(notifications.scheduled, isEmpty);
    });

    testWidgets('are not offered when the Instance does not look for dates', (
      tester,
    ) async {
      await _start(tester, instance: FakeInstance());

      await openSettings(tester);

      expect(find.text('Reminders'), findsNothing);
    });
  });

  testWidgets('with the app lock on, Reminders do not tell what the date '
      'is', (tester) async {
    final notifications = FakeLocalNotifications();
    await _start(
      tester,
      notifications: notifications,
      preferences: await _remindersOn(locked: true),
      locked: true,
    );

    expect(notifications.scheduled, hasLength(2));
    for (final reminder in notifications.scheduled) {
      expect(reminder.title, 'Upcoming date');
      expect(reminder.body, 'A date in your Calendar is coming up.');
    }
  });

  testWidgets('turning the app lock on while Reminders are still being '
      'scheduled leaves only Reminders that tell nothing', (tester) async {
    final slowRun = Completer<void>();
    final notifications = FakeLocalNotifications()..holdNext = slowRun;
    await _start(
      tester,
      notifications: notifications,
      preferences: await _remindersOn(),
      locked: true,
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );

    await container.read(appLockControllerProvider.notifier).enable(_prompt);
    await tester.pumpAndSettle();
    slowRun.complete();
    await tester.pumpAndSettle();

    expect(notifications.mostRunsAtOnce, 1);
    expect(notifications.scheduled, hasLength(2));
    for (final reminder in notifications.scheduled) {
      expect(reminder.title, 'Upcoming date');
    }
  });

  testWidgets('signing out removes the Reminders', (tester) async {
    final notifications = FakeLocalNotifications();
    await _start(
      tester,
      notifications: notifications,
      preferences: await _remindersOn(),
    );
    expect(notifications.scheduled, isNotEmpty);

    await tester.tap(find.byTooltip('Accounts'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Sign out'));
    await tester.pumpAndSettle();

    expect(notifications.scheduled, isEmpty);
  });

  testWidgets('switching to an Account whose Capabilities have no Calendar '
      'removes the Reminders', (tester) async {
    final notifications = FakeLocalNotifications();
    final noRead = {...FakeApiKey.allScopes}..remove('read');
    await _start(
      tester,
      instance: _calendarInstance()
        ..keys[fakeBobApiKey] = FakeApiKey(username: 'bob', scopes: noRead),
      store: twoAccountsStore(),
      notifications: notifications,
      preferences: await _remindersOn(),
    );
    expect(notifications.scheduled, isNotEmpty);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
    await container
        .read(connectionControllerProvider.notifier)
        .switchAccount('b2');
    await tester.pumpAndSettle();

    expect(notifications.scheduled, isEmpty);
  });

  group('when Capability detection fails', () {
    const bobKey = 'pai_bbbb2222_B0bB0bB0bB0bB0bB0bB0bB0b';

    /// Capability detection reads the Libraries; the session is answered
    /// before [FakeInstance.failRequest] runs.
    bool isLibrariesRead(RequestOptions request, String key) =>
        request.uri.path == '/api/libraries' &&
        request.headers['x-api-key'] == key;

    testWidgets('an Account switch schedules no Reminders from the '
        'Account switched from', (tester) async {
      final notifications = FakeLocalNotifications();
      final instance = _calendarInstance()
        ..keys[bobKey] = const FakeApiKey(username: 'bob')
        ..failRequest = (r) => isLibrariesRead(r, bobKey) ? 500 : null;
      final store = FakeCredentialStore()
        ..accounts = AccountList(
          accounts: [
            Account(id: 'a1', credentials: fakeInstanceCredentials),
            Account(
              id: 'b2',
              credentials: Credentials(
                url: fakeInstanceCredentials.url,
                apiKey: bobKey,
              ),
            ),
          ],
          activeId: 'a1',
        );
      await _start(
        tester,
        instance: instance,
        store: store,
        notifications: notifications,
        preferences: await _remindersOn(),
      );
      final before = notifications.scheduled;
      expect(before, isNotEmpty);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      await container
          .read(connectionControllerProvider.notifier)
          .switchAccount('b2');
      await tester.pumpAndSettle();

      expect(container.read(capabilitiesProvider).hasError, isTrue);
      expect([
        for (final n in notifications.scheduled)
          ReminderTarget.tryParse(n.payload)!.accountId,
      ], isNot(contains('b2')));
      expect(notifications.scheduled, same(before));
    });

    testWidgets('a cold start keeps the Reminders scheduled earlier', (
      tester,
    ) async {
      final earlier = ScheduledNotification(
        at: DateTime(2026, 12, 14, 9),
        title: 'Notice period ends',
        body: 'Tomorrow',
        payload: reminderPayload(accountId: Account.legacyId, documentId: 42),
      );
      final notifications = FakeLocalNotifications()..scheduled = [earlier];
      final instance = _calendarInstance()
        ..failRequest = (r) =>
            isLibrariesRead(r, FakeInstance.validKey) ? 500 : null;

      await _start(
        tester,
        instance: instance,
        notifications: notifications,
        preferences: await _remindersOn(),
      );

      expect(notifications.scheduled, [earlier]);
    });
  });

  testWidgets('tapping a Reminder opens its Document', (tester) async {
    final notifications = FakeLocalNotifications();
    await _start(
      tester,
      notifications: notifications,
      preferences: await _remindersOn(),
    );

    notifications.tap(notifications.scheduled.last.payload);
    await tester.pumpAndSettle();

    expect(find.byTooltip('Details'), findsOneWidget);
  });

  testWidgets('a Reminder tapped while Settings are open is dropped', (
    tester,
  ) async {
    final notifications = FakeLocalNotifications();
    await _start(
      tester,
      notifications: notifications,
      preferences: await _remindersOn(),
    );
    await openSettings(tester);

    notifications.tap(notifications.scheduled.last.payload);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Details'), findsNothing);
  });

  testWidgets('a Reminder that started the app opens its Document', (
    tester,
  ) async {
    await _start(
      tester,
      notifications: FakeLocalNotifications(
        launchedWith: reminderPayload(
          accountId: Account.legacyId,
          documentId: 42,
        ),
      ),
    );

    expect(find.byTooltip('Details'), findsOneWidget);
  });

  testWidgets('a Reminder of another Account is dropped', (tester) async {
    final notifications = FakeLocalNotifications();
    await _start(tester, notifications: notifications);

    notifications.tap(reminderPayload(accountId: 'other', documentId: 42));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Details'), findsNothing);
    expect(overviewScreen, findsOneWidget);
  });

  testWidgets('Add to calendar hands the date to the calendar app as an '
      'iCalendar file when no native calendar insert is available', (
    tester,
  ) async {
    final share = FakeShareService();
    await _start(
      tester,
      share: share,
      deviceCalendar: FakeDeviceCalendar(handled: false),
    );
    await openFromNavigationMenu(tester, 'Calendar');
    expect(find.byType(CalendarScreen), findsOneWidget);

    await tester.tap(find.byTooltip('Add to calendar').at(1));
    await tester.pumpAndSettle();

    final file = share.shared.single;
    expect(file.name, 'Rent due.ics');
    expect(file.mimeType, 'text/calendar');
    final ics = utf8.decode(file.bytes);
    expect(ics, contains('SUMMARY:Rent due\r\n'));
    expect(ics, contains('DTSTART;VALUE=DATE:20261128\r\n'));
    expect(
      ics,
      contains('DESCRIPTION:From the Document: Invoice ACME 2026-10\r\n'),
    );
  });

  testWidgets('Add to calendar keeps a title with a slash whole in the file '
      'name', (tester) async {
    final share = FakeShareService();
    await _start(
      tester,
      share: share,
      deviceCalendar: FakeDeviceCalendar(handled: false),
      instance: FakeInstance(calendarEnabled: true)
        ..calendarEvents = const [
          FakeCalendarEvent(1, title: 'Rent 05/2026', date: '2026-12-01'),
        ],
    );
    await openFromNavigationMenu(tester, 'Calendar');

    await tester.tap(find.byTooltip('Add to calendar'));
    await tester.pumpAndSettle();

    expect(share.shared.single.name, 'Rent 05-2026.ics');
  });
}
