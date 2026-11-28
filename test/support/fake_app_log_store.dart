import 'package:paperless_ai/core/logging/app_log.dart';

/// In-memory [AppLogStore] for tests.
class FakeAppLogStore implements AppLogStore {
  FakeAppLogStore([Iterable<AppLogEntry> initial = const []])
    : entries = List<AppLogEntry>.of(initial);

  final List<AppLogEntry> entries;
  int clears = 0;

  @override
  Future<List<AppLogEntry>> readAll() async => List.unmodifiable(entries);

  @override
  Future<void> append(AppLogEntry entry) async {
    entries.add(entry);
    if (entries.length > FileAppLogStore.defaultMaxEntries) {
      entries.removeAt(0);
    }
  }

  @override
  Future<void> clear() async {
    clears++;
    entries.clear();
  }
}
