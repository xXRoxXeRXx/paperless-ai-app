import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override, ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/cursor_page.dart';
import 'package:paperless_ai/features/calendar/data/calendar_event.dart';
import 'package:paperless_ai/features/calendar/presentation/calendar_providers.dart';
import 'package:paperless_ai/features/documents/data/document.dart';
import 'package:paperless_ai/features/documents/data/document_detail.dart';
import 'package:paperless_ai/features/documents/data/document_facets.dart';
import 'package:paperless_ai/features/documents/data/document_file.dart';
import 'package:paperless_ai/features/documents/data/document_metadata.dart';
import 'package:paperless_ai/features/documents/data/semantic_match.dart';
import 'package:paperless_ai/features/documents/presentation/document_detail_controller.dart';
import 'package:paperless_ai/features/documents/presentation/document_filters.dart';
import 'package:paperless_ai/features/documents/presentation/document_invalidation.dart';
import 'package:paperless_ai/features/documents/presentation/document_list_controller.dart';
import 'package:paperless_ai/features/documents/presentation/document_selection.dart';
import 'package:paperless_ai/features/documents/presentation/semantic_search_controller.dart';
import 'package:paperless_ai/features/home/presentation/overview_stats.dart';
import 'package:paperless_ai/features/home/presentation/recent_documents.dart';

/// Every view [DocumentInvalidation] may refresh, by name.
enum _View {
  detail1,
  detail2,
  file1,
  thumbnail1,
  metadata,
  facets,
  recentDocuments,
  recentAddedCount,
  semanticResults,
  calendar,
  upcoming,
  list,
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

void main() {
  late Map<_View, int> builds;
  late List<String> listCalls;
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
    _View.recentAddedCount => overviewRecentAddedCountProvider,
    _View.semanticResults => semanticResultsProvider,
    _View.calendar => calendarEventsProvider,
    _View.upcoming => allUpcomingEventsProvider,
    _View.list => documentListProvider,
  };

  setUp(() {
    builds = {};
    listCalls = [];
    container = ProviderContainer(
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
    addTearDown(container.dispose);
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

  const aggregateViews = {
    _View.facets,
    _View.recentDocuments,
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

  test('removed Documents leave the list and the selection, drop their '
      'detail, file and thumbnail, and refresh every aggregate view', () {
    container.read(documentSelectionProvider.notifier).open(1);

    invalidation().documentsRemoved([1]);

    expect(refreshed(), {
      _View.detail1,
      _View.file1,
      _View.thumbnail1,
      ...aggregateViews,
    });
    expect(listCalls, ['remove 1']);
    expect(container.read(documentSelectionProvider), isNull);
  });

  test('removing another Document keeps the selection', () {
    container.read(documentSelectionProvider.notifier).open(2);

    invalidation().documentsRemoved([1]);

    expect(container.read(documentSelectionProvider), 2);
  });

  test('removing several Documents refreshes each and the views', () {
    invalidation().documentsRemoved([1, 2]);

    expect(refreshed(), {
      _View.detail1,
      _View.detail2,
      _View.file1,
      _View.thumbnail1,
      ...aggregateViews,
    });
    expect(listCalls, ['remove 1', 'remove 2']);
  });

  test('a removal batch takes each Document off the list as it goes and '
      'refreshes the views once at its end', () {
    final batch = invalidation().removalBatch()..removed(1);

    expect(listCalls, ['remove 1']);
    expect(refreshed(), {_View.detail1, _View.file1, _View.thumbnail1});

    builds.clear();
    batch
      ..removed(2)
      ..finish();

    expect(listCalls, ['remove 1', 'remove 2']);
    expect(refreshed(), {_View.detail2, ...aggregateViews});
  });

  test('a removal batch that removed nothing refreshes nothing', () {
    invalidation().removalBatch().finish();

    expect(refreshed(), isEmpty);
  });

  test('purged Documents drop only their detail, file and thumbnail', () {
    invalidation().documentsPurged([1]);

    expect(refreshed(), {_View.detail1, _View.file1, _View.thumbnail1});
    expect(listCalls, isEmpty);
  });

  test('changed Documents refresh the detail of each', () {
    invalidation().documentsChanged([1, 2]);

    expect(refreshed(), containsAll([_View.detail1, _View.detail2]));
  });

  test('a Document list nobody shows is not loaded', () {
    final fresh = ProviderContainer(
      overrides: [
        documentListProvider.overrideWith(
          () => _FakeDocumentList(listCalls, () => fail('list loaded')),
        ),
      ],
    );
    addTearDown(fresh.dispose);
    final invalidation = fresh.read(documentInvalidationProvider);

    invalidation
      ..documentsChanged([1])
      ..documentsRemoved([1]);

    expect(fresh.read(documentListProvider.exists), isFalse);
    expect(fresh.read(documentSelectionProvider.exists), isFalse);
    expect(listCalls, isEmpty);
  });

  test('restored Documents reload the Document list and refresh every '
      'aggregate view', () {
    invalidation().documentsRestored([1]);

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
