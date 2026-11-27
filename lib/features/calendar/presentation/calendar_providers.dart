import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock/now.dart';
import '../data/calendar_event.dart';
import '../data/calendar_repository.dart';

/// How many upcoming dates the Overview previews.
const upcomingEventCount = 3;

/// Every date the Instance found in Documents, earliest first, for the
/// Calendar. Empty while disconnected.
final calendarEventsProvider = FutureProvider<List<CalendarEvent>>((ref) async {
  final repository = ref.watch(calendarRepositoryProvider);
  if (repository == null) return const [];
  return repository.fetchEvents();
}, retry: (_, _) => null);

/// The next [upcomingEventCount] dates from today on, earliest first, for
/// the Overview. Empty while disconnected.
final upcomingEventsProvider = FutureProvider<List<CalendarEvent>>((ref) async {
  final repository = ref.watch(calendarRepositoryProvider);
  if (repository == null) return const [];
  final today = ref.read(nowProvider)();
  final events = await repository.fetchEvents(from: today);
  return events
      .where((e) => e.isUpcoming(today))
      .take(upcomingEventCount)
      .toList();
}, retry: (_, _) => null);
