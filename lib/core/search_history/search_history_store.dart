import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../connection/connection_controller.dart';
import '../credentials/account.dart';
import '../preferences/preference_store.dart';

/// Which search a Recent Search was submitted to.
enum SearchKind { keyword, semantic }

/// How many Recent Searches of one kind are kept, newest first.
const maxRecentSearches = 10;

/// [history] with [query] submitted: trimmed, put first, an earlier entry
/// that differs only in case dropped, and cut to [maxRecentSearches]. A
/// blank [query] leaves [history] as it was.
List<String> withRecentSearch(List<String> history, String query) {
  final text = query.trim();
  if (text.isEmpty) return history;
  final key = text.toLowerCase();
  return [
    text,
    ...history.where((q) => q.toLowerCase() != key),
  ].take(maxRecentSearches).toList();
}

/// Where one Account's Recent Searches are kept on the device, per
/// [SearchKind], in the [PreferenceStore]. They never reach the Instance.
class SearchHistoryStore {
  SearchHistoryStore(this._prefs, {this.accountId = Account.legacyId});

  final PreferenceStore _prefs;

  /// The Account whose Recent Searches these are.
  final String accountId;

  String _key(SearchKind kind) =>
      accountScoped('search_history_${kind.name}', accountId);

  /// The Recent Searches of [kind], newest first; none when nothing is
  /// stored or it cannot be read.
  Future<List<String>> read(SearchKind kind) async {
    final raw = await _prefs.getString(_key(kind));
    if (raw == null) return const [];
    try {
      final json = jsonDecode(raw);
      if (json is! List) return const [];
      return [for (final q in json) ?(q is String ? q : null)];
    } on FormatException {
      return const [];
    }
  }

  /// Replaces the Recent Searches of [kind] with [queries].
  Future<void> write(SearchKind kind, List<String> queries) => queries.isEmpty
      ? _prefs.remove(_key(kind))
      : _prefs.setString(_key(kind), jsonEncode(queries));

  /// Deletes the Recent Searches of every kind.
  Future<void> clear() async {
    for (final kind in SearchKind.values) {
      await _prefs.remove(_key(kind));
    }
  }
}

/// The search history store of the Account with the given id.
final searchHistoryStoreForAccountProvider =
    Provider.family<SearchHistoryStore, String>(
      (ref, accountId) => SearchHistoryStore(
        ref.watch(preferenceStoreProvider),
        accountId: accountId,
      ),
    );

/// The search history store of the active Account.
final searchHistoryStoreProvider = Provider<SearchHistoryStore>(
  (ref) => ref.watch(
    searchHistoryStoreForAccountProvider(ref.watch(activeAccountIdProvider)),
  ),
);
