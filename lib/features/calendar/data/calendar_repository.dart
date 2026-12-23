import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock/iso_day.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/instance_client.dart';
import '../../../core/instance/instance_error.dart';
import 'calendar_event.dart';
import 'paperless_ai_calendar_json.dart';

/// Reads the dates the Instance found in Documents (`GET /api/calendar`).
/// Hidden dates are left out.
class CalendarRepository {
  CalendarRepository({required this._client});

  final InstanceClient _client;

  /// The dates from [from] on (every date when null), earliest first.
  Future<List<CalendarEvent>> fetchEvents({DateTime? from}) async {
    final json = await _client.getJson(
      '/api/calendar',
      query: {'from': ?(from == null ? null : formatIsoDay(from))},
    );
    if (json is! Map || json['events'] is! List) {
      throw const NotPaperlessAiError();
    }
    return [
      for (final entry in json['events'] as List)
        ?parsePaperlessAiCalendarEvent(entry),
    ]..sort(compareCalendarEvents);
  }
}

/// The [CalendarRepository] of the current connection; null while
/// disconnected.
final calendarRepositoryProvider = Provider<CalendarRepository?>((ref) {
  final client = ref.watch(instanceClientProvider);
  if (client == null) return null;
  return CalendarRepository(client: client);
});
