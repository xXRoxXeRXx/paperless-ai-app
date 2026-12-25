import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/page_edits/pending_page_edits_store.dart';

import '../../support/fake_preference_store.dart';

void main() {
  late FakePreferenceStore preferences;
  late PendingPageEditsStore store;

  setUp(() {
    preferences = FakePreferenceStore();
    store = PendingPageEditsStore(preferences, accountId: 'a1');
  });

  const first = PendingPageEdit(documentId: 1, taskId: 't1');
  const second = PendingPageEdit(documentId: 2, archiveChecksum: 'c2');

  test('keeps changes made at the same time, one edit per Document', () async {
    await Future.wait([
      store.add(const PendingPageEdit(documentId: 1, taskId: 'earlier')),
      store.add(second),
      store.add(first),
    ]);
    expect(await store.read(), unorderedEquals([first, second]));

    await store.remove(1);
    expect(await store.read(), [second]);
    await store.clear();
    expect(preferences.values.containsKey(store.key), isFalse);
  });

  test('keeps the edits of each Account apart', () async {
    await store.add(first);
    final other = PendingPageEditsStore(preferences, accountId: 'b2');
    expect(await other.read(), isEmpty);
  });

  test('keeps when an edit was sent; edits of earlier versions have no '
      'time', () async {
    final edit = first.withSince(DateTime(2026, 12, 25, 10));
    await store.add(edit);
    expect(await store.read(), [edit]);

    preferences.values[store.key] = '[{"documentId":1,"taskId":"t1"}]';
    expect(await store.read(), const [first]);
  });

  test('ignores what it cannot read', () async {
    preferences.values[store.key] = 'not json';
    expect(await store.read(), isEmpty);
    preferences.values[store.key] = '[{"taskId":"t"},{"documentId":3}]';
    expect(await store.read(), const [PendingPageEdit(documentId: 3)]);
  });
}
