import 'package:flutter/foundation.dart';

import '../../../core/preferences/preference_store.dart';
import 'calendar_event.dart';

/// The hour of the day (local time) at which Reminders come.
const reminderHour = 9;

/// How many Reminders are kept scheduled at most, the soonest first. iOS
/// keeps no more than 64 pending notifications per app.
const maxScheduledReminders = 50;

/// The user's Reminder choice: on or off, and how many days before a
/// Calendar date it comes. One choice for the device, applied to the
/// active Account's Calendar. Kept in the [PreferenceStore].
@immutable
class CalendarReminderSettings {
  const CalendarReminderSettings({this.enabled = false, this.leadDays = 1});

  /// Off, one day ahead.
  static const off = CalendarReminderSettings();

  /// The lead times the user can pick, in days.
  static const leadDayChoices = [1, 3, 7];

  static const _enabledKey = 'calendar_reminders_enabled';
  static const _leadDaysKey = 'calendar_reminders_lead_days';

  final bool enabled;
  final int leadDays;

  /// The kept choice; [off] until the user picks, or when it cannot be
  /// read.
  static Future<CalendarReminderSettings> read(PreferenceStore store) async {
    try {
      final days = await store.getInt(_leadDaysKey);
      return CalendarReminderSettings(
        enabled: await store.getBool(_enabledKey) ?? false,
        leadDays: leadDayChoices.contains(days) ? days! : off.leadDays,
      );
    } on Object {
      return off;
    }
  }

  /// Keeps this choice for the next app start.
  Future<void> write(PreferenceStore store) async {
    await store.setBool(_enabledKey, enabled);
    await store.setInt(_leadDaysKey, leadDays);
  }

  CalendarReminderSettings copyWith({bool? enabled, int? leadDays}) =>
      CalendarReminderSettings(
        enabled: enabled ?? this.enabled,
        leadDays: leadDays ?? this.leadDays,
      );

  @override
  bool operator ==(Object other) =>
      other is CalendarReminderSettings &&
      other.enabled == enabled &&
      other.leadDays == leadDays;

  @override
  int get hashCode => Object.hash(enabled, leadDays);
}

/// One Reminder to schedule: [event] is reminded of [at] (local time).
@immutable
class PlannedReminder {
  const PlannedReminder({required this.event, required this.at});

  final CalendarEvent event;
  final DateTime at;
}

/// The Reminders for [events]: each at [reminderHour] [leadDays] days
/// before its date, leaving out those whose time is not after [now],
/// soonest first and at most [limit].
List<PlannedReminder> planCalendarReminders(
  List<CalendarEvent> events, {
  required int leadDays,
  required DateTime now,
  int limit = maxScheduledReminders,
}) {
  final plan = [
    for (final event in events)
      PlannedReminder(
        event: event,
        at: DateTime(
          event.day.year,
          event.day.month,
          event.day.day - leadDays,
          reminderHour,
        ),
      ),
  ].where((r) => r.at.isAfter(now)).toList();
  plan.sort((a, b) {
    final byTime = a.at.compareTo(b.at);
    return byTime != 0 ? byTime : compareCalendarEvents(a.event, b.event);
  });
  return plan.take(limit).toList();
}

const _payloadPrefix = 'calendar-reminder';

/// What a Reminder carries for when it is tapped: the Account and the
/// Document. No titles, so nothing of the Document is kept with it.
String reminderPayload({required String accountId, required int documentId}) =>
    '$_payloadPrefix:$documentId:$accountId';

/// The Document a tapped Reminder opens, and the Account it belongs to.
@immutable
class ReminderTarget {
  const ReminderTarget({required this.accountId, required this.documentId});

  /// Null when [payload] is not a Reminder's.
  static ReminderTarget? tryParse(String? payload) {
    if (payload == null) return null;
    final parts = payload.split(':');
    if (parts.length < 3 || parts.first != _payloadPrefix) return null;
    final documentId = int.tryParse(parts[1]);
    final accountId = parts.skip(2).join(':');
    if (documentId == null || accountId.isEmpty) return null;
    return ReminderTarget(accountId: accountId, documentId: documentId);
  }

  final String accountId;
  final int documentId;

  @override
  bool operator ==(Object other) =>
      other is ReminderTarget &&
      other.accountId == accountId &&
      other.documentId == documentId;

  @override
  int get hashCode => Object.hash(accountId, documentId);
}
