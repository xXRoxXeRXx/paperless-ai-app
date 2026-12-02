import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/search_history/search_history_store.dart';

import '../../support/fake_preference_store.dart';

void main() {
  test('nothing stored reads as no Recent Searches', () async {
    final store = SearchHistoryStore(FakePreferenceStore());
    expect(await store.read(SearchKind.keyword), isEmpty);
    expect(await store.read(SearchKind.semantic), isEmpty);
  });

  test('keeps keyword and semantic searches apart across restarts', () async {
    final prefs = FakePreferenceStore();
    await SearchHistoryStore(prefs).write(SearchKind.keyword, ['tax 2025']);
    await SearchHistoryStore(prefs)
        .write(SearchKind.semantic, ['when does my lease end?']);

    final restarted = SearchHistoryStore(prefs);
    expect(await restarted.read(SearchKind.keyword), ['tax 2025']);
    expect(await restarted.read(SearchKind.semantic), [
      'when does my lease end?',
    ]);
  });

  test('each Account keeps its own Recent Searches', () async {
    final prefs = FakePreferenceStore();
    await SearchHistoryStore(
      prefs,
      accountId: 'a1',
    ).write(SearchKind.keyword, ['insurance']);

    expect(
      await SearchHistoryStore(prefs, accountId: 'a2').read(SearchKind.keyword),
      isEmpty,
    );
    expect(
      await SearchHistoryStore(prefs, accountId: 'a1').read(SearchKind.keyword),
      ['insurance'],
    );
  });

  test('clear deletes both kinds', () async {
    final prefs = FakePreferenceStore();
    final store = SearchHistoryStore(prefs);
    await store.write(SearchKind.keyword, ['tax']);
    await store.write(SearchKind.semantic, ['lease']);

    await store.clear();

    expect(await store.read(SearchKind.keyword), isEmpty);
    expect(await store.read(SearchKind.semantic), isEmpty);
  });

  test('unreadable data reads as no Recent Searches', () async {
    final prefs = FakePreferenceStore();
    final store = SearchHistoryStore(prefs);
    await store.write(SearchKind.keyword, ['tax']);
    for (final key in [...prefs.values.keys]) {
      if (prefs.values[key] is String) prefs.values[key] = '{not json';
    }
    expect(await store.read(SearchKind.keyword), isEmpty);
  });

  group('withRecentSearch', () {
    test('puts the query first, trimmed', () {
      expect(withRecentSearch(['b'], '  a  '), ['a', 'b']);
    });

    test('ignores a blank query', () {
      expect(withRecentSearch(['b'], '   '), ['b']);
    });

    test('moves a repeated query to the top, ignoring case, with the new '
        'spelling', () {
      expect(withRecentSearch(['b', 'Tax', 'c'], 'tax'), ['tax', 'b', 'c']);
    });

    test('keeps at most the newest $maxRecentSearches', () {
      final full = [for (var i = 0; i < maxRecentSearches; i++) 'q$i'];
      final updated = withRecentSearch(full, 'new');
      expect(updated, hasLength(maxRecentSearches));
      expect(updated.first, 'new');
      expect(updated, isNot(contains('q${maxRecentSearches - 1}')));
    });
  });
}
