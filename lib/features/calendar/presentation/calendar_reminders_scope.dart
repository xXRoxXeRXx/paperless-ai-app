import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/launch_runner.dart';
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

/// The Reminders to schedule on the device, worded in [locale]; null
/// while that is not known yet.
///
/// None while Reminders are off, while disconnected, or when the Instance
/// does not look for dates. While something is still loading, the
/// Reminders scheduled earlier stay.
final wantedRemindersProvider = Provider.autoDispose
    .family<List<ScheduledNotification>?, Locale>((ref, locale) {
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
      final l10n = lookupAppLocalizations(locale);
      final leadDays = settings.leadDays;
      final plan = planCalendarReminders(
        events.requireValue,
        leadDays: leadDays,
        now: ref.read(nowProvider)(),
      );
      final when = calendarRelativeDayText(l10n, leadDays);
      // The lock screen shows notifications to anyone holding the device:
      // with the app lock on, they tell nothing of the date.
      final private = lock.settings.enabled;
      return [
        for (final reminder in plan)
          ScheduledNotification(
            at: reminder.at,
            title: private ? l10n.reminderPrivateTitle : reminder.event.title,
            body: private
                ? l10n.reminderPrivateBody
                : _reminderBody(l10n, reminder.event, when),
            payload: reminderPayload(
              accountId: status.account.id,
              documentId: reminder.event.documentId,
            ),
          ),
      ];
    });

String _reminderBody(AppLocalizations l10n, CalendarEvent event, String when) =>
    [
      event.time == null ? when : '$when · ${event.time}',
      calendarKindText(l10n, event.kind),
      event.documentTitle ?? l10n.calendarUntitledDocument,
    ].join(' · ');

/// Keeps the Reminders scheduled on the device in step with
/// [wantedRemindersProvider] in the app's language, and takes tapped
/// Reminders to the [LaunchRunner]. Wraps the whole app, so it runs as
/// long as the app does.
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

  Locale? _locale;
  ProviderSubscription<List<ScheduledNotification>?>? _wanted;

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
    if (!mounted || target == null) return;
    requestLaunch(
      ref,
      ReminderLaunch(documentId: target.documentId),
      accountId: target.accountId,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The app's language words the Reminders: follow it.
    final locale = Localizations.localeOf(context);
    if (locale == _locale) return;
    _locale = locale;
    final channelName = lookupAppLocalizations(locale).reminderChannelName;
    _wanted?.close();
    _wanted = ref.listenManual(
      wantedRemindersProvider(locale),
      (_, wanted) => _keep(wanted, channelName),
      fireImmediately: true,
    );
  }

  /// Schedules [wanted] unless it is not known yet or already scheduled.
  void _keep(List<ScheduledNotification>? wanted, String channelName) {
    if (wanted == null) return;
    if (_scheduled != null && listEquals(wanted, _scheduled)) return;
    _scheduled = wanted;
    unawaited(_schedule(wanted, channelName));
  }

  @override
  void dispose() {
    _wanted?.close();
    super.dispose();
  }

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
        // when the wanted Reminders change, unless a newer scheduling
        // follows anyway.
        if (scheduling == _latestScheduling) _scheduled = null;
        await logger.warning(
          'reminders',
          'Could not schedule Reminders (${error.runtimeType})',
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
