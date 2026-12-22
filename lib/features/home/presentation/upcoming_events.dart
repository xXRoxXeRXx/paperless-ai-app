import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../calendar/data/calendar_event.dart';
import '../../calendar/presentation/calendar_event_item.dart';
import '../../calendar/presentation/calendar_providers.dart';
import 'overview_preview.dart';

/// The next three dates found in Documents, on the Overview above the
/// latest Documents; "See all" opens the Calendar. Shown only when the
/// Calendar is available.
class UpcomingEvents extends ConsumerWidget {
  const UpcomingEvents({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return OverviewPreview<CalendarEvent>(
      title: l10n.homeUpcoming,
      onSeeAll: () => context.push(AppRoutes.calendar),
      items: ref.watch(upcomingEventsProvider),
      itemBuilder: (context, event) => CalendarEventItem(event: event),
      emptyText: l10n.homeUpcomingEmpty,
      failedText: l10n.homeUpcomingFailed,
      onRetry: () => ref.invalidate(allUpcomingEventsProvider),
    );
  }
}
