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

/// Every upcoming date from today on, earliest first, for the Overview
/// (shared between the upcoming preview and the 7-day deadline count).
/// Empty while disconnected.
final allUpcomingEventsProvider = FutureProvider<List<CalendarEvent>>((
  ref,
) async {
  final repository = ref.watch(calendarRepositoryProvider);
  if (repository == null) return const [];
  final today = ref.read(nowProvider)();
  final events = await repository.fetchEvents(from: today);
  return events.where((e) => e.isUpcoming(today)).toList();
}, retry: (_, _) => null);

/// The next [upcomingEventCount] dates from today on, earliest first, for
/// the Overview. Empty while disconnected.
final upcomingEventsProvider = FutureProvider<List<CalendarEvent>>((ref) async {
  final events = await ref.watch(allUpcomingEventsProvider.future);
  return events.take(upcomingEventCount).toList();
}, retry: (_, _) => null);
