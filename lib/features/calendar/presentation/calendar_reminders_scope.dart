import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/clock/now.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/launch/pending_launch.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/notifications/local_notifications.dart';
import '../../../core/storage/serial_queue.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../app_lock/presentation/app_lock_controller.dart';
import '../data/calendar_event.dart';
import '../data/calendar_reminders.dart';
import 'calendar_event_item.dart';
import 'calendar_providers.dart';
import 'calendar_reminders_controller.dart';

/// Keeps the Reminders scheduled on the device in step with the user's
/// choice, the active Account's Calendar, its Capabilities, the app lock
/// and the app's language, and takes tapped Reminders into the
/// [pendingLaunchProvider]. Wraps the whole app, so it runs as long as the
/// app does.
///
/// No Reminders while they are off, while disconnected, or when the
/// Instance does not look for dates. While something is still loading,
/// the Reminders scheduled earlier stay.
class CalendarRemindersScope extends ConsumerStatefulWidget {
  const CalendarRemindersScope({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<CalendarRemindersScope> createState() =>
      _CalendarRemindersScopeState();
}

class _CalendarRemindersScopeState
    extends ConsumerState<CalendarRemindersScope> {
  /// What was last scheduled; null before the first time.
  List<ScheduledNotification>? _scheduled;

  /// Runs one scheduling at a time, so an older run never overwrites a
  /// newer one (such as unredacted Reminders after the app lock went on).
  final _schedulings = SerialQueue();

  /// Counts the schedulings asked for; a queued one that is no longer the
  /// latest is skipped.
  var _latestScheduling = 0;

  @override
  void initState() {
    super.initState();
    // The Reminder that started the app may come at once, while the tree
    // builds; it is kept a moment later.
    ref
        .read(localNotificationsProvider)
        .listen((payload) => scheduleMicrotask(() => _open(payload)));
  }

  void _open(String? payload) {
    final target = ReminderTarget.tryParse(payload);
    if (!mounted || target == null || _onSettings) return;
    ref
        .read(pendingLaunchProvider.notifier)
        .request(
          ReminderLaunch(documentId: target.documentId),
          accountId: target.accountId,
        );
  }

  /// True while Settings show. They are outside the App Shell, where
  /// targets open, so a Reminder tapped there would open only on leaving
  /// them, by surprise; it is dropped instead.
  bool get _onSettings => AppRoutes.anyConnection.contains(
    ref.read(routerProvider).state.matchedLocation,
  );

  /// The Reminders to schedule; null while that is not known yet.
  List<ScheduledNotification>? _wanted(AppLocalizations l10n) {
    final settings = ref.watch(calendarReminderProvider).value;
    final connection = ref.watch(connectionControllerProvider);
    if (settings == null || connection.isLoading) return null;
    final status = connection.value;
    if (!settings.enabled || status is! Connected) return const [];

    // Not known while detecting or after detection failed (offline, for
    // example): the Reminders scheduled earlier stay.
    final capabilities = ref.watch(capabilitiesProvider).current;
    if (capabilities == null) return null;
    if (!capabilities.calendar.isAvailable) return const [];

    final lock = ref.watch(appLockControllerProvider).value;
    final events = ref.watch(allUpcomingEventsProvider);
    if (lock == null || !events.hasValue || events.isLoading) return null;
    return _notifications(
      l10n,
      events.requireValue,
      leadDays: settings.leadDays,
      accountId: status.account.id,
      private: lock.settings.enabled,
    );
  }

  List<ScheduledNotification> _notifications(
    AppLocalizations l10n,
    List<CalendarEvent> events, {
    required int leadDays,
    required String accountId,
    required bool private,
  }) {
    final plan = planCalendarReminders(
      events,
      leadDays: leadDays,
      now: ref.read(nowProvider)(),
    );
    final when = calendarRelativeDayText(l10n, leadDays);
    return [
      for (final reminder in plan)
        ScheduledNotification(
          at: reminder.at,
          // The lock screen shows notifications to anyone holding the
          // device: with the app lock on, they tell nothing of the date.
          title: private ? l10n.reminderPrivateTitle : reminder.event.title,
          body: private
              ? l10n.reminderPrivateBody
              : _body(l10n, reminder.event, when),
          payload: reminderPayload(
            accountId: accountId,
            documentId: reminder.event.documentId,
          ),
        ),
    ];
  }

  String _body(AppLocalizations l10n, CalendarEvent event, String when) => [
    event.time == null ? when : '$when · ${event.time}',
    calendarKindText(l10n, event.kind),
    event.documentTitle ?? l10n.calendarUntitledDocument,
  ].join(' · ');

  Future<void> _schedule(
    List<ScheduledNotification> wanted,
    String channelName,
  ) {
    final scheduling = ++_latestScheduling;
    return _schedulings.run(() async {
      // Skipped once a newer scheduling is asked for, or the app is gone.
      if (scheduling != _latestScheduling || !mounted) return;
      final notifications = ref.read(localNotificationsProvider);
      final logger = ref.read(appLoggerProvider);
      try {
        await notifications.replaceScheduled(wanted, channelName: channelName);
      } on Object catch (error) {
        // A device that cannot schedule must not stop the app. Tried again
        // on the next build, unless a newer scheduling follows anyway.
        if (scheduling == _latestScheduling) _scheduled = null;
        await logger.warning(
          'reminders',
          'Could not schedule Reminders (${error.runtimeType})',
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final wanted = _wanted(l10n);
    if (wanted != null &&
        (_scheduled == null || !listEquals(wanted, _scheduled))) {
      _scheduled = wanted;
      unawaited(_schedule(wanted, l10n.reminderChannelName));
    }
    return widget.child;
  }
}
