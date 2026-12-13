import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/documents/data/document_query.dart';
import 'package:paperless_ai/features/documents/presentation/document_list_controller.dart';
import 'package:paperless_ai/features/documents/presentation/document_sort_preference.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_preference_store.dart';
import '../../support/test_container.dart';

const _titleAZ = DocumentSort(DocumentSortField.title, descending: false);
const _addedNewest = DocumentSort(DocumentSortField.added, descending: true);

void main() {
  late FakePreferenceStore preferences;

  setUp(() => preferences = FakePreferenceStore());

  /// The query once the stored sort order is read.
  Future<DocumentQuery> queryOnStart(ProviderContainer container) async {
    final sub = container.listen(documentQueryProvider, (_, _) {});
    addTearDown(sub.close);
    await container.read(documentSortPreferenceProvider.future);
    return container.read(documentQueryProvider);
  }

  group('stored value', () {
    test('every sort order reads back as it was stored', () {
      for (final field in DocumentSortField.values) {
        for (final descending in [true, false]) {
          final sort = DocumentSort(field, descending: descending);
          expect(
            DocumentSortPreference.decode(DocumentSortPreference.encode(sort)),
            sort,
          );
        }
      }
    });

    for (final stored in ['size_desc', 'added_up', 'added', '', 'a_b_c']) {
      test('"$stored" is no sort order', () {
        expect(DocumentSortPreference.decode(stored), isNull);
      });
    }
  });

  test('the list starts newest created first until one is picked', () async {
    final container = testContainer(preferences: preferences);

    expect((await queryOnStart(container)).sort, DocumentSort.newestCreated);
  });

  test('an unknown stored sort order falls back to newest created', () async {
    preferences.values[DocumentSortPreference.key] = 'size_desc';
    final container = testContainer(preferences: preferences);

    expect((await queryOnStart(container)).sort, DocumentSort.newestCreated);
  });

  test('the picked sort order is kept for the next app start', () async {
    final first = testContainer(preferences: preferences);
    await queryOnStart(first);
    first.read(documentQueryProvider.notifier).setSort(_titleAZ);
    await pumpEventQueue();
    expect(preferences.values[DocumentSortPreference.key], 'title_asc');

    final restarted = testContainer(preferences: preferences);
    expect((await queryOnStart(restarted)).sort, _titleAZ);
  });

  test('a filter set while the sort order is read stays', () async {
    preferences.values[DocumentSortPreference.key] = 'added_desc';
    final container = testContainer(preferences: preferences);
    final sub = container.listen(documentQueryProvider, (_, _) {});
    addTearDown(sub.close);

    container
        .read(documentQueryProvider.notifier)
        .update((q) => q.copyWith(text: 'invoice'));
    await container.read(documentSortPreferenceProvider.future);
    await pumpEventQueue();

    final query = container.read(documentQueryProvider);
    expect(query.text, 'invoice');
    expect(query.sort, _addedNewest);
  });

  test(
    'switching Accounts keeps the sort order and clears the filters',
    () async {
      const bobKey = 'bob-key';
      final instance = FakeInstance()
        ..keys[bobKey] = const FakeApiKey(username: 'bob');
      final url = InstanceUrl.parse(FakeInstance.baseUrl);
      final store = FakeCredentialStore()
        ..accounts = AccountList(
          accounts: [
            Account(
              id: 'a1',
              credentials: Credentials(url: url, apiKey: FakeInstance.validKey),
            ),
            Account(
              id: 'b2',
              credentials: Credentials(url: url, apiKey: bobKey),
            ),
          ],
          activeId: 'a1',
        );
      final container = testContainer(
        instance: instance,
        store: store,
        preferences: preferences,
      );
      await container.read(connectionControllerProvider.future);
      await queryOnStart(container);
      container.read(documentQueryProvider.notifier)
        ..setSort(_titleAZ)
        ..update((q) => q.copyWith(text: 'invoice'));

      await container
          .read(connectionControllerProvider.notifier)
          .switchAccount('b2');
      final query = container.read(documentQueryProvider);

      expect(query.sort, _titleAZ);
      expect(query.text, isEmpty);
    },
  );
}
