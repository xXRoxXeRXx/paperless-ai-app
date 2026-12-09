import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../connection/connection_controller.dart';
import '../storage/serial_queue.dart';
import 'search_history_store.dart';

export 'search_history_store.dart' show SearchKind;

/// The active Account's Recent Searches of one [SearchKind], newest first.
/// Only submitted searches are recorded, never what is typed on the way;
/// they stay on the device. Disconnecting deletes them all (see
/// [ConnectionController.disconnect]).
class SearchHistoryController extends AsyncNotifier<List<String>> {
  SearchHistoryController(this.kind);

  final SearchKind kind;

  SearchHistoryStore get _store => ref.read(searchHistoryStoreProvider);

  final _changes = SerialQueue();

  @override
  Future<List<String>> build() async {
    // Reloads on every connection change, so a disconnect empties it.
    if (ref.watch(connectedCredentialsProvider) == null) return const [];
    try {
      return await ref.watch(searchHistoryStoreProvider).read(kind);
    } on Object {
      // An unreadable history must not stop searching.
      return const [];
    }
  }

  /// Puts [query] first; a blank one is ignored.
  Future<void> record(String query) =>
      _change((history) => withRecentSearch(history, query));

  /// Removes [query].
  Future<void> remove(String query) => _change(
    (history) => [
      for (final q in history)
        if (q != query) q,
    ],
  );

  /// Removes every Recent Search of this kind.
  Future<void> clear() => _change((_) => const []);

  /// Applies [update] after the earlier changes, so none is lost, and
  /// keeps the result.
  Future<void> _change(List<String> Function(List<String> history) update) =>
      _changes.run(() async {
        final before = await future;
        final after = update(before);
        if (identical(after, before) || !ref.mounted) return;
        state = AsyncData(after);
        await _store.write(kind, after);
      });
}

/// The active Account's Recent Searches of one [SearchKind], newest first.
final searchHistoryProvider =
    AsyncNotifierProvider.family<
      SearchHistoryController,
      List<String>,
      SearchKind
    >(SearchHistoryController.new);
