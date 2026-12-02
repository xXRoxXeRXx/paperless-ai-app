import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/notifications/local_notifications.dart';
import '../../../core/preferences/preference_store.dart';
import '../data/calendar_reminders.dart';

/// The user's Reminder choice ([CalendarReminderSettings]), kept for the
/// next app start. Scheduling follows it in `CalendarRemindersScope`.
class CalendarReminderController
    extends AsyncNotifier<CalendarReminderSettings> {
  PreferenceStore get _store => ref.read(preferenceStoreProvider);

  @override
  Future<CalendarReminderSettings> build() =>
      CalendarReminderSettings.read(ref.watch(preferenceStoreProvider));

  /// Turns Reminders on once the user allows notifications, asking the
  /// system first. False, with Reminders left off, when they are not
  /// allowed.
  Future<bool> enable() async {
    final allowed = await ref
        .read(localNotificationsProvider)
        .requestPermission();
    if (!allowed) return false;
    await _set((s) => s.copyWith(enabled: true));
    return true;
  }

  /// Turns Reminders off; the scheduled ones go.
  Future<void> disable() => _set((s) => s.copyWith(enabled: false));

  /// Reminders come [days] before a date from now on.
  Future<void> selectLeadDays(int days) =>
      _set((s) => s.copyWith(leadDays: days));

  Future<void> _set(
    CalendarReminderSettings Function(CalendarReminderSettings) update,
  ) async {
    final next = update(await future);
    state = AsyncData(next);
    await next.write(_store);
  }
}

/// The user's Reminder choice, app-wide.
final calendarReminderProvider =
    AsyncNotifierProvider<CalendarReminderController, CalendarReminderSettings>(
      CalendarReminderController.new,
    );
