import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override, ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/chat_history/chat_history_store.dart';
import 'package:paperless_ai/core/connection/account_work.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/instance/cursor_page.dart';
import 'package:paperless_ai/core/pinned_documents/pinned_documents_store.dart';
import 'package:paperless_ai/features/calendar/data/calendar_event.dart';
import 'package:paperless_ai/features/calendar/presentation/calendar_providers.dart';
import 'package:paperless_ai/features/chat/data/chat_message.dart';
import 'package:paperless_ai/features/chat/data/saved_chat.dart';
import 'package:paperless_ai/features/documents/data/document.dart';
import 'package:paperless_ai/features/documents/data/document_detail.dart';
import 'package:paperless_ai/features/documents/data/document_facets.dart';
import 'package:paperless_ai/features/documents/data/document_file.dart';
import 'package:paperless_ai/features/documents/data/document_metadata.dart';
import 'package:paperless_ai/features/documents/data/documents_repository.dart';
import 'package:paperless_ai/features/documents/data/semantic_match.dart';
import 'package:paperless_ai/features/documents/presentation/document_detail_controller.dart';
import 'package:paperless_ai/features/documents/presentation/document_filters.dart';
import 'package:paperless_ai/features/documents/presentation/document_invalidation.dart';
import 'package:paperless_ai/features/documents/presentation/document_list_controller.dart';
import 'package:paperless_ai/features/documents/presentation/document_selection.dart';
import 'package:paperless_ai/features/documents/presentation/pinned_documents_controller.dart';
import 'package:paperless_ai/features/documents/presentation/semantic_search_controller.dart';
import 'package:paperless_ai/features/home/presentation/overview_stats.dart';
import 'package:paperless_ai/features/home/presentation/recent_documents.dart';

import '../../../support/fake_account_stores.dart';
import '../../../support/fake_chat_history_store.dart';
import '../../../support/fake_credential_store.dart';
import '../../../support/fake_instance.dart';
import '../../../support/fake_pinned_documents_store.dart';
import '../../../support/test_container.dart';

/// Every view [DocumentInvalidation] may refresh, by name.
enum _View {
  detail1,
  detail2,
  file1,
  thumbnail1,
  metadata,
  facets,
  recentDocuments,
  countedTotal,
  recentAddedCount,
  semanticResults,
  calendar,
  upcoming,
  list,
}

class _UndeletableChatHistoryStore extends FakeChatHistoryStore {
  @override
  Future<void> delete(String id) => throw StateError('disk');
}

class _UndeletablePinnedDocumentsStore extends FakePinnedDocumentsStore {
  @override
  Future<void> remove(int documentId) => throw StateError('disk');
}

/// The Document list, recording what it was asked to do.
class _FakeDocumentList extends DocumentListController {
  _FakeDocumentList(this.calls, this.onBuild);

  final List<String> calls;
  final void Function() onBuild;

  @override
  Future<DocumentListState> build() {
    onBuild();
    return Completer<DocumentListState>().future;
  }

  @override
  Future<void> refresh() async => calls.add('refresh');

  @override
  void removeDocument(int id) => calls.add('remove $id');
}

final _refProvider = Provider<Ref>((ref) => ref);

void main() {
  late Map<_View, int> builds;
  late List<String> listCalls;
  late FakeAccountStores stores;
  late ProviderContainer container;

  /// Counts the builds of [view]; its value never arrives, which no
  /// intent waits for.
  Future<T> counted<T>(_View view) {
    builds[view] = (builds[view] ?? 0) + 1;
    return Completer<T>().future;
  }

  ProviderListenable<Object?> listenableOf(_View view) => switch (view) {
    _View.detail1 => documentDetailProvider(1),
    _View.detail2 => documentDetailProvider(2),
    _View.file1 => documentFileProvider(1),
    _View.thumbnail1 => documentThumbnailProvider(1),
    _View.metadata => documentMetadataProvider,
    _View.facets => documentFacetsProvider,
    _View.recentDocuments => recentDocumentsPageProvider,
    _View.countedTotal => overviewCountedTotalProvider,
    _View.recentAddedCount => overviewRecentAddedCountProvider,
    _View.semanticResults => semanticResultsProvider,
    _View.calendar => calendarEventsProvider,
    _View.upcoming => allUpcomingEventsProvider,
    _View.list => documentListProvider,
  };

  /// Documents 1 and 2 are pinned and chatted about in [account].
  void keepOnDevice(String account) {
    for (final id in [1, 2]) {
      final chat = SavedChat(
        key: DocumentChatKey(id),
        updatedAt: DateTime(2026, 12),
        messages: const [ChatMessage.question('What is this?')],
      );
      stores.historyOf(account).records[chat.key.id] = chat.encode();
      stores.pinnedDocumentsOf(account)
        ..entries[id] = PinnedDocument(
          documentId: id,
          title: 'Pinned',
          pinnedAt: DateTime.utc(2026, 12),
        )
        ..files[id] = Uint8List(1);
    }
  }

  setUp(() async {
    builds = {};
    listCalls = [];
    stores = FakeAccountStores();
    keepOnDevice('a1');
    keepOnDevice('b2');
    container = testContainer(
      instance: FakeInstance(
        keys: const {
          FakeInstance.validKey: FakeApiKey(),
          fakeBobApiKey: FakeApiKey(),
        },
      ),
      store: twoAccountsStore(),
      accountStores: stores,
      overrides: <Override>[
        documentDetailProvider.overrideWith(
          (ref, id) =>
              counted<DocumentDetail>(id == 1 ? _View.detail1 : _View.detail2),
        ),
        documentFileProvider.overrideWith(
          (ref, id) => counted<DocumentFile>(_View.file1),
        ),
        documentThumbnailProvider.overrideWith(
          (ref, id) => counted<Uint8List?>(_View.thumbnail1),
        ),
        documentMetadataProvider.overrideWith(
          (ref) => counted<DocumentMetadata>(_View.metadata),
        ),
        documentFacetsProvider.overrideWith(
          (ref) => counted<DocumentFacets>(_View.facets),
        ),
        recentDocumentsPageProvider.overrideWith(
          (ref) => counted<CursorPage<DocumentRow>>(_View.recentDocuments),
        ),
        overviewCountedTotalProvider.overrideWith(
          (ref) => counted<DocumentCount>(_View.countedTotal),
        ),
        overviewRecentAddedCountProvider.overrideWith(
          (ref) => counted<StatCount>(_View.recentAddedCount),
        ),
        semanticResultsProvider.overrideWith(
          (ref) => counted<List<SemanticMatch>?>(_View.semanticResults),
        ),
        calendarEventsProvider.overrideWith(
          (ref) => counted<List<CalendarEvent>>(_View.calendar),
        ),
        allUpcomingEventsProvider.overrideWith(
          (ref) => counted<List<CalendarEvent>>(_View.upcoming),
        ),
        documentListProvider.overrideWith(
          () => _FakeDocumentList(
            listCalls,
            () => builds[_View.list] = (builds[_View.list] ?? 0) + 1,
          ),
        ),
      ],
    );
    await container.read(connectionControllerProvider.future);
    for (final view in _View.values) {
      container.listen(listenableOf(view), (_, _) {});
    }
    container.listen(documentSelectionProvider, (_, _) {});
    builds.clear();
  });

  /// The views built again since [setUp], after reading each one.
  Set<_View> refreshed() {
    for (final view in _View.values) {
      container.read(listenableOf(view));
    }
    return builds.keys.toSet();
  }

  DocumentInvalidation invalidation() =>
      container.read(documentInvalidationProvider);

  AccountWork work() => AccountWork.start(container.read(_refProvider));

  /// The Documents of [account] that still have a Document Chat, a pin and
  /// an offline file on the device.
  void expectKept(List<int> ids, {String account = 'a1'}) {
    expect(stores.historyOf(account).records.keys, [
      for (final id in ids) 'document-$id',
    ]);
    expect(stores.pinnedDocumentsOf(account).entries.keys, ids);
    expect(stores.pinnedDocumentsOf(account).files.keys, ids);
  }

  Future<void> switchToBob() async {
    await container
        .read(connectionControllerProvider.notifier)
        .switchAccount('b2');
    await pumpEventQueue();
    refreshed();
    builds.clear();
    listCalls.clear();
  }

  const aggregateViews = {
    _View.facets,
    _View.recentDocuments,
    _View.countedTotal,
    _View.recentAddedCount,
    _View.semanticResults,
    _View.calendar,
    _View.upcoming,
  };

  test('changed Documents refresh their detail, the names, the Document '
      'list and every aggregate view', () {
    invalidation().documentsChanged([1]);

    expect(refreshed(), {_View.detail1, _View.metadata, ...aggregateViews});
    expect(listCalls, ['refresh']);
  });

  test('trashed Documents leave the list, the selection and the device, '
      'drop their detail, file and thumbnail, and refresh every aggregate '
      'view', () async {
    container.read(documentSelectionProvider.notifier).open(1);

    await invalidation().documentsTrashed([1], work: work());

    expect(refreshed(), {
      _View.detail1,
      _View.file1,
      _View.thumbnail1,
      ...aggregateViews,
    });
    expect(listCalls, ['remove 1']);
    expect(container.read(documentSelectionProvider), isNull);
    expectKept([2]);
    final pinned = await container.read(pinnedDocumentsProvider.future);
    expect(pinned.map((p) => p.documentId), [2]);
    expectKept([1, 2], account: 'b2');
  });

  test('Documents whose trashing is not confirmed leave the views but stay '
      'on the device', () async {
    container.read(documentSelectionProvider.notifier).open(1);

    invalidation().documentsLeaving([1], work: work());
    await pumpEventQueue();

    expect(refreshed(), {
      _View.detail1,
      _View.file1,
      _View.thumbnail1,
      ...aggregateViews,
    });
    expect(listCalls, ['remove 1']);
    expect(container.read(documentSelectionProvider), isNull);
    expectKept([1, 2]);
  });

  test('what happened in an Account left cleans up its device data and '
      'leaves the views of the other one alone', () async {
    final started = work();
    await switchToBob();

    invalidation()
      ..documentsLeaving([1], work: started)
      ..documentsRestored([1], work: started);
    expectKept([1, 2]);
    await invalidation().documentsTrashed([1], work: started);
    expectKept([2]);
    await invalidation().documentsPurged([2], work: started);
    expectKept([]);
    final batch = invalidation().trashBatch(work: started);
    await batch.trashed(1);
    batch.finish();

    expect(refreshed(), isEmpty);
    expect(listCalls, isEmpty);
    expectKept([1, 2], account: 'b2');
  });

  test('a Document Chat that cannot be deleted does not keep the pin, and '
      'no failure is thrown', () async {
    stores.histories['a1'] = _UndeletableChatHistoryStore();
    stores.pinnedDocuments['a1'] = _UndeletablePinnedDocumentsStore();
    keepOnDevice('a1');
    container
      ..invalidate(chatHistoryStoreForAccountProvider('a1'))
      ..invalidate(pinnedDocumentsStoreForAccountProvider('a1'));

    await invalidation().documentsTrashed([1], work: work());
    await invalidation().documentsPurged([1], work: work());
    expectKept([1, 2]);

    stores.pinnedDocuments['a1'] = FakePinnedDocumentsStore();
    keepOnDevice('a1');
    container.invalidate(pinnedDocumentsStoreForAccountProvider('a1'));
    await invalidation().documentsTrashed([1], work: work());
    expect(stores.pinnedDocumentsOf('a1').entries.keys, [2]);
  });

  test('trashing another Document keeps the selection', () async {
    container.read(documentSelectionProvider.notifier).open(2);

    await invalidation().documentsTrashed([1], work: work());

    expect(container.read(documentSelectionProvider), 2);
  });

  test('trashing several Documents refreshes each and the views', () async {
    await invalidation().documentsTrashed([1, 2], work: work());

    expect(refreshed(), {
      _View.detail1,
      _View.detail2,
      _View.file1,
      _View.thumbnail1,
      ...aggregateViews,
    });
    expect(listCalls, ['remove 1', 'remove 2']);
    expectKept([]);
  });

  test('a trash batch takes each Document off the list as it goes and '
      'refreshes the views once at its end', () async {
    final batch = invalidation().trashBatch(work: work());
    await batch.trashed(1);
    expectKept([2]);

    expect(listCalls, ['remove 1']);
    expect(refreshed(), {_View.detail1, _View.file1, _View.thumbnail1});

    builds.clear();
    await batch.trashed(2);
    batch.finish();

    expect(listCalls, ['remove 1', 'remove 2']);
    expect(refreshed(), {_View.detail2, ...aggregateViews});
  });

  test('a trash batch that trashed nothing refreshes nothing', () {
    invalidation().trashBatch(work: work()).finish();

    expect(refreshed(), isEmpty);
  });

  test('purged Documents drop only their detail, file and thumbnail, and '
      'what is still left on the device', () async {
    await invalidation().documentsPurged([1], work: work());

    expect(refreshed(), {_View.detail1, _View.file1, _View.thumbnail1});
    expect(listCalls, isEmpty);
    expectKept([2]);
  });

  test('changed Documents refresh the detail of each', () {
    invalidation().documentsChanged([1, 2]);

    expect(refreshed(), containsAll([_View.detail1, _View.detail2]));
  });

  test('a Document list nobody shows is not loaded', () async {
    final fresh = testContainer(
      instance: FakeInstance(),
      store: twoAccountsStore(),
      overrides: [
        documentListProvider.overrideWith(
          () => _FakeDocumentList(listCalls, () => fail('list loaded')),
        ),
      ],
    );
    await fresh.read(connectionControllerProvider.future);
    final invalidation = fresh.read(documentInvalidationProvider);

    invalidation.documentsChanged([1]);
    await invalidation.documentsTrashed([
      1,
    ], work: AccountWork.start(fresh.read(_refProvider)));

    expect(fresh.read(documentListProvider.exists), isFalse);
    expect(fresh.read(documentSelectionProvider.exists), isFalse);
    expect(listCalls, isEmpty);
  });

  test('restored Documents reload the Document list and refresh every '
      'aggregate view', () {
    invalidation().documentsRestored([1], work: work());

    expect(refreshed(), {
      _View.detail1,
      _View.file1,
      _View.thumbnail1,
      _View.list,
      ...aggregateViews,
    });
  });

  test('added Documents refresh the Document list, the names and every '
      'aggregate view', () {
    invalidation().documentsAdded();

    expect(refreshed(), {_View.metadata, ...aggregateViews});
    expect(listCalls, ['refresh']);
  });

  test('created metadata refreshes the names', () {
    invalidation().metadataCreated();

    expect(refreshed(), {_View.metadata});
  });

  test('renamed or deleted metadata also reloads the Document list and '
      'its filter counts', () {
    invalidation().metadataChanged();

    expect(refreshed(), {_View.metadata, _View.list, _View.facets});
  });
}
