import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/calendar/device_calendar.dart';
import '../../../core/clock/now.dart';
import '../../../core/share/share_service.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_snack_bar.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/calendar_event.dart';
import '../data/calendar_ics.dart';

/// One date found in a Document, kept to two lines: a badge with its
/// month and day, its title with how far away it is (and its time), and
/// its kind with the Document it comes from. Tapping it opens that
/// Document.
class CalendarEventItem extends ConsumerWidget {
  const CalendarEventItem({
    super.key,
    required this.event,
    this.canAddToCalendar = false,
    this.isNext = false,
  });

  final CalendarEvent event;

  /// Highlights the date as the one that comes next: its badge as today's,
  /// and how far away it is in the accent colour.
  final bool isNext;

  /// Shows an Add to calendar button at the end of the row, which hands
  /// the date to the device's calendar app (see [addToDeviceCalendar]).
  final bool canAddToCalendar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final now = ref.watch(nowProvider)();
    final today = DateTime(now.year, now.month, now.day);
    final days = event.day.difference(today).inDays;
    final when = calendarRelativeDayText(l10n, days);
    final document = event.documentTitle ?? l10n.calendarUntitledDocument;
    return AppListItem(
      leading: AppListLeading.widget(
        CalendarDayBadge(day: event.day, highlighted: isNext || days == 0),
      ),
      title: event.title,
      trailing: AppListTrailing.text(
        event.time == null ? when : '$when · ${event.time}',
        highlighted: isNext,
      ),
      subtitle: '${calendarKindText(l10n, event.kind)} · $document',
      titleMaxLines: 1,
      subtitleMaxLines: 1,
      action: canAddToCalendar
          ? AppIconButton(
              icon: Icons.edit_calendar_outlined,
              tooltip: l10n.calendarAddToCalendar,
              onPressed: () => addToDeviceCalendar(context, ref, event),
            )
          : null,
      onTap: () => context.push(AppRoutes.documentDetail(event.documentId)),
    );
  }
}

/// Hands [event] to the device's calendar app without needing calendar
/// permissions: on Android via the native `ACTION_INSERT` calendar intent,
/// and on other platforms (such as iOS) as an iCalendar file through the
/// share sheet. Says so when that failed.
Future<void> addToDeviceCalendar(
  BuildContext context,
  WidgetRef ref,
  CalendarEvent event,
) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final description = l10n.calendarIcsDescription(
    event.documentTitle ?? l10n.calendarUntitledDocument,
  );
  final span = calendarEventSpan(event);
  try {
    final handled = await ref
        .read(deviceCalendarProvider)
        .addEvent(
          DeviceCalendarEvent(
            title: event.title,
            description: description,
            start: span.start,
            end: span.end,
            allDay: span.allDay,
          ),
        );
    if (handled) return;
    final ics = calendarEventIcs(
      event,
      description: description,
      stamp: ref.read(nowProvider)(),
    );
    await ref
        .read(shareServiceProvider)
        .share(
          SharedFile(
            bytes: utf8.encode(ics),
            // A slash would cut the name short: the file is named by
            // what follows it.
            name: '${event.title.replaceAll(RegExp(r'[\\/]'), '-')}.ics',
            mimeType: 'text/calendar',
          ),
        );
  } on Object {
    showAppSnackBar(messenger, l10n.calendarAddFailed);
  }
}

/// The month and day of a date, stacked in a small rounded box; a
/// [highlighted] one (today, or the next date on the Overview) is filled in
/// the primary container colour.
class CalendarDayBadge extends StatelessWidget {
  const CalendarDayBadge({
    super.key,
    required this.day,
    this.highlighted = false,
  });

  final DateTime day;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final foreground = highlighted
        ? colors.onPrimaryContainer
        : colors.onSurface;
    return Container(
      width: AppListTokens.leadingImage,
      height: AppListTokens.leadingImage,
      decoration: BoxDecoration(
        color: highlighted
            ? colors.primaryContainer
            : colors.surfaceContainerHighest,
        borderRadius: const BorderRadius.all(
          Radius.circular(AppListTokens.leadingImageRadius),
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            DateFormat.MMM(locale).format(day).replaceAll('.', ''),
            style: theme.textTheme.labelSmall?.copyWith(
              color: highlighted
                  ? colors.onPrimaryContainer
                  : colors.onSurfaceVariant,
              height: AppTypeTokens.dayBadgeLineHeight,
            ),
          ),
          Text(
            '${day.day}',
            style: theme.textTheme.titleMedium?.copyWith(
              color: foreground,
              height: AppTypeTokens.dayBadgeLineHeight,
            ),
          ),
        ],
      ),
    );
  }
}

/// Translated name of a [CalendarEventKind].
String calendarKindText(AppLocalizations l10n, CalendarEventKind kind) =>
    switch (kind) {
      CalendarEventKind.appointment => l10n.calendarKindAppointment,
      CalendarEventKind.due => l10n.calendarKindDue,
      CalendarEventKind.deadline => l10n.calendarKindDeadline,
      CalendarEventKind.expiry => l10n.calendarKindExpiry,
      CalendarEventKind.other => l10n.calendarKindOther,
    };

/// How far a date [days] away from today is: today, tomorrow, in 5 days,
/// yesterday, 5 days ago.
String calendarRelativeDayText(AppLocalizations l10n, int days) =>
    switch (days) {
      0 => l10n.calendarToday,
      1 => l10n.calendarTomorrow,
      -1 => l10n.calendarYesterday,
      > 1 => l10n.calendarInDays(days),
      _ => l10n.calendarDaysAgo(-days),
    };
