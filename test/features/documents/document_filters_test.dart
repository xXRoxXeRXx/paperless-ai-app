import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/widgets/app_button_group.dart';
import 'package:paperless_ai/core/widgets/app_filter_sheet.dart';
import 'package:paperless_ai/core/widgets/app_search_field.dart';
import 'package:paperless_ai/core/widgets/app_segmented_list.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

/// Invoice (5) on 1 and 2, Tax (7) on 2, Private (8) on 3.
FakeInstance _instance() => FakeInstance()
  ..tags = const [
    FakeMetadataItem(5, 'Invoice'),
    FakeMetadataItem(7, 'Tax'),
    FakeMetadataItem(8, 'Private'),
  ]
  ..correspondents = const [
    FakeMetadataItem(3, 'ACME Corp'),
    FakeMetadataItem(4, 'City Council'),
  ]
  ..documentTypes = const [
    FakeMetadataItem(1, 'Bill'),
    FakeMetadataItem(2, 'Letter'),
  ]
  ..documents = const [
    FakeDocument(
      1,
      title: 'ACME bill',
      tags: [5],
      correspondent: 3,
      documentType: 1,
      created: '2026-03-10',
      added: '2026-03-11T09:00:00.000Z',
    ),
    FakeDocument(
      2,
      title: 'Tax bill',
      tags: [5, 7],
      correspondent: 4,
      documentType: 1,
      created: '2026-06-10',
      added: '2026-06-11T09:00:00.000Z',
    ),
    FakeDocument(
      3,
      title: 'Council letter',
      tags: [8],
      correspondent: 4,
      documentType: 2,
      created: '2026-09-10',
      added: '2026-09-11T09:00:00.000Z',
    ),
  ];

Future<void> _openDocuments(WidgetTester tester, FakeInstance instance) async {
  await pumpTestApp(
    tester,
    locale: const Locale('en'),
    instance: instance,
    store: FakeCredentialStore(_credentials),
  );
  await tester.tap(find.text('Documents'));
  await tester.pumpAndSettle();
}

Future<void> _openFilters(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Filters'));
  await tester.pumpAndSettle();
}

Future<void> _closeFilters(WidgetTester tester) async {
  await tester.tap(find.text('Done'));
  await tester.pumpAndSettle();
}

/// The filter option [label] in the open filter sheet.
Finder _option(String label) =>
    find.descendant(of: find.byType(BottomSheet), matching: find.text(label));

/// Scrolls the filter sheet until the option [label] is in view.
Future<void> _reveal(WidgetTester tester, String label) async {
  final sheet = find
      .descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(Scrollable),
      )
      .first;
  if (_option(label).evaluate().isEmpty) {
    // Built lazily: scroll back to the top, then down until it appears.
    tester.state<ScrollableState>(sheet).position.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(_option(label), 100, scrollable: sheet);
  }
  await tester.ensureVisible(_option(label));
  await tester.pumpAndSettle();
}

/// Shows the options of [category] (Tags, Correspondent, Document type)
/// through the sheet's button group.
Future<void> _category(WidgetTester tester, String category) async {
  final sheet = find
      .descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(Scrollable),
      )
      .first;
  tester.state<ScrollableState>(sheet).position.jumpTo(0);
  await tester.pumpAndSettle();
  await tester.tap(
    find.descendant(
      of: find.byType(AppButtonGroup<FilterCategory>),
      matching: find.text(category),
    ),
  );
  await tester.pumpAndSettle();
}

/// Types [text] into the sheet's search field.
Future<void> _search(WidgetTester tester, String text) async {
  await tester.enterText(
    find.descendant(
      of: find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(AppSearchField),
      ),
      matching: find.byType(TextField),
    ),
    text,
  );
  await tester.pumpAndSettle();
}

/// Taps the filter option [label] in the open filter sheet.
Future<void> _pick(WidgetTester tester, String label) async {
  await _reveal(tester, label);
  await tester.tap(_option(label));
  await tester.pumpAndSettle();
}

/// Expects [count] next to the filter option [label].
Future<void> _expectCount(
  WidgetTester tester,
  String label,
  String count,
) async {
  await _reveal(tester, label);
  expect(
    find.descendant(
      of: find.ancestor(of: _option(label), matching: find.byType(ListTile)),
      matching: find.text(count),
    ),
    findsOneWidget,
  );
}

bool _isPage(RequestOptions request) =>
    request.uri.path == '/api/documents' &&
    request.uri.queryParameters['count'] != 'false';

Map<String, String> _lastPageQuery(FakeInstance instance) =>
    instance.requests.where(_isPage).last.uri.queryParameters;

/// The segment surface of the filter option [label].
Finder _segmentOf(String label) =>
    find.ancestor(of: _option(label), matching: find.byType(AppListSegment));

/// Whether the segment holding [label] ends its group at the top and at
/// the bottom, where it gets the large corners.
(bool, bool) _ends(WidgetTester tester, String label) {
  final segment = tester.widget<AppListSegment>(_segmentOf(label));
  return (segment.first, segment.last);
}

void main() {
  testWidgets('the sheet is titled, a button group picks whose options are '
      'listed and each group is a segmented list', (tester) async {
    await _openDocuments(tester, _instance());

    await _openFilters(tester);

    expect(
      tester.getSemantics(_option('Filters')),
      isSemantics(isHeader: true, label: 'Filters'),
    );
    final group = tester.widget<AppButtonGroup<FilterCategory>>(
      find.byType(AppButtonGroup<FilterCategory>),
    );
    expect(
      [for (final o in group.options) o.label],
      ['Tags', 'Correspondent', 'Document type', 'Date'],
    );
    expect(group.selected, FilterCategory.tags);
    // The tag match (any, all, none) is no longer offered.
    expect(_option('Any'), findsNothing);
    expect(_option('None'), findsNothing);
    expect(_option('Created'), findsNothing);

    // Each group is one segmented list: rounded at its ends only.
    await _reveal(tester, 'Invoice');
    expect(_ends(tester, 'Invoice'), (true, false));
    expect(_ends(tester, 'Tax'), (false, false));
    expect(_ends(tester, 'Private'), (false, true));
    expect(_option('ACME Corp'), findsNothing);

    await _category(tester, 'Correspondent');
    expect(_option('Invoice'), findsNothing);
    expect(_ends(tester, 'ACME Corp'), (true, false));
    expect(_ends(tester, 'City Council'), (false, true));

    await _category(tester, 'Document type');
    expect(_option('ACME Corp'), findsNothing);
    expect(_ends(tester, 'Bill'), (true, false));
    expect(_ends(tester, 'Letter'), (false, true));

    await _category(tester, 'Date');
    expect(_option('Bill'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(AppSearchField),
      ),
      findsNothing,
    );
    expect(_ends(tester, 'Created'), (true, false));
    expect(_ends(tester, 'Added'), (false, true));
  });

  testWidgets('the search field narrows the listed options by name, clearing '
      'it lists them all again', (tester) async {
    await _openDocuments(tester, _instance());
    await _openFilters(tester);

    await _search(tester, 'iNV');
    expect(_option('Invoice'), findsOneWidget);
    expect(_option('Tax'), findsNothing);
    expect(_option('Private'), findsNothing);
    expect(_ends(tester, 'Invoice'), (true, true));

    await _search(tester, 'zzz');
    expect(_option('Invoice'), findsNothing);
    expect(_option('No matching entries.'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(_option('Invoice'), findsOneWidget);
    expect(_option('Tax'), findsOneWidget);
    expect(_option('Private'), findsOneWidget);
    expect(_option('No matching entries.'), findsNothing);
  });

  testWidgets('the search applies to the category shown and starts over '
      'when another one is picked', (tester) async {
    await _openDocuments(tester, _instance());
    await _openFilters(tester);

    await _category(tester, 'Correspondent');
    expect(find.text('Search correspondents'), findsOneWidget);
    await _search(tester, 'city');
    expect(_option('City Council'), findsOneWidget);
    expect(_option('ACME Corp'), findsNothing);

    await _category(tester, 'Tags');
    expect(find.text('Search tags'), findsOneWidget);
    expect(_option('Invoice'), findsOneWidget);
    expect(_option('Tax'), findsOneWidget);
  });

  testWidgets('tag options show counts and picking one narrows the list', (
    tester,
  ) async {
    final instance = _instance();
    await _openDocuments(tester, instance);

    await _openFilters(tester);
    await _expectCount(tester, 'Invoice', '2');
    await _expectCount(tester, 'Tax', '1');

    await _pick(tester, 'Invoice');
    await _closeFilters(tester);

    expect(_lastPageQuery(instance)['tags'], '5');
    expect(find.text('ACME bill'), findsOneWidget);
    expect(find.text('Tax bill'), findsOneWidget);
    expect(find.text('Council letter'), findsNothing);
    expect(find.text('Any tag: Invoice'), findsOneWidget);
  });

  testWidgets('correspondent and document type narrow the list, with counts', (
    tester,
  ) async {
    final instance = _instance();
    await _openDocuments(tester, instance);
    await _openFilters(tester);
    await _category(tester, 'Correspondent');
    await _expectCount(tester, 'City Council', '2');
    await _pick(tester, 'City Council');
    await _category(tester, 'Document type');
    await _expectCount(tester, 'Letter', '1');
    await _pick(tester, 'Bill');
    await _closeFilters(tester);

    final query = _lastPageQuery(instance);
    expect(query['correspondent'], '4');
    expect(query['documentType'], '1');
    expect(find.text('Tax bill'), findsOneWidget);
    expect(find.text('ACME bill'), findsNothing);
    expect(find.text('Council letter'), findsNothing);
    expect(find.text('From: City Council'), findsOneWidget);
    expect(find.text('Type: Bill'), findsOneWidget);
  });

  testWidgets('created and added date ranges narrow the list', (tester) async {
    final instance = _instance();
    await _openDocuments(tester, instance);
    await _openFilters(tester);
    await _category(tester, 'Date');

    await _pickRange(tester, 'Created', '05/01/2026', '09/30/2026');
    await _pickRange(tester, 'Added', '01/01/2026', '07/31/2026');
    await _closeFilters(tester);

    final query = _lastPageQuery(instance);
    expect(query['createdFrom'], '2026-05-01');
    expect(query['createdTo'], '2026-09-30');
    expect(query['addedFrom'], '2026-01-01');
    expect(query['addedTo'], '2026-07-31');
    expect(find.text('Tax bill'), findsOneWidget);
    expect(find.text('ACME bill'), findsNothing);
    expect(find.text('Council letter'), findsNothing);
    expect(find.text('Created: May 1, 2026 – Sep 30, 2026'), findsOneWidget);
    expect(find.text('Added: Jan 1, 2026 – Jul 31, 2026'), findsOneWidget);
  });

  testWidgets('removing a chip drops only that filter', (tester) async {
    final instance = _instance();
    await _openDocuments(tester, instance);
    await _openFilters(tester);
    await _pick(tester, 'Invoice');
    await _category(tester, 'Correspondent');
    await _pick(tester, 'City Council');
    await _closeFilters(tester);
    expect(find.text('ACME bill'), findsNothing);

    await tester.tap(
      find.descendant(
        of: find.ancestor(
          of: find.text('From: City Council'),
          matching: find.byType(InputChip),
        ),
        matching: find.byTooltip('Remove filter'),
      ),
    );
    await tester.pumpAndSettle();

    final query = _lastPageQuery(instance);
    expect(query.containsKey('correspondent'), isFalse);
    expect(query['tags'], '5');
    expect(find.text('From: City Council'), findsNothing);
    expect(find.text('Any tag: Invoice'), findsOneWidget);
    expect(find.text('ACME bill'), findsOneWidget);
  });

  testWidgets('without facets the options still work, just without counts', (
    tester,
  ) async {
    final instance = _instance()
      ..failRequest = (r) => r.uri.path == '/api/documents/facets' ? 409 : null;
    await _openDocuments(tester, instance);
    await _openFilters(tester);

    await _reveal(tester, 'Invoice');
    expect(
      find.descendant(
        of: find.ancestor(
          of: _option('Invoice'),
          matching: find.byType(ListTile),
        ),
        matching: find.text('2'),
      ),
      findsNothing,
    );
    await _pick(tester, 'Invoice');
    await _closeFilters(tester);

    expect(_lastPageQuery(instance)['tags'], '5');
  });

  group('Libraries namespace the filter ids', () {
    /// Household (1) and Family (3) both have a tag 5, with other names.
    FakeInstance twoLibraries() => FakeInstance()
      ..tags = const [
        FakeMetadataItem(5, 'Invoice', libraryId: 1),
        FakeMetadataItem(6, 'Utilities', libraryId: 1),
        FakeMetadataItem(5, 'Grades', libraryId: 3),
      ]
      ..correspondents = const [
        FakeMetadataItem(3, 'ACME Corp', libraryId: 1),
        FakeMetadataItem(4, 'School', libraryId: 3),
      ]
      ..documentTypes = const [
        FakeMetadataItem(1, 'Bill', libraryId: 1),
        FakeMetadataItem(2, 'Report', libraryId: 3),
      ]
      ..documents = const [
        FakeDocument(1, title: 'Power bill', tags: [5], libraryId: 1),
        FakeDocument(2, title: 'School report', tags: [5], libraryId: 3),
      ];

    testWidgets('a chosen Library offers only its own filter options', (
      tester,
    ) async {
      await _openDocuments(tester, twoLibraries());
      await _chooseLibrary(tester, from: 'All libraries', to: 'Family');

      await _openFilters(tester);

      Finder anywhere(String label) => find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text(label, skipOffstage: false),
      );
      // The sheet builds lazily: check each section once it is in view.
      await _reveal(tester, 'Grades');
      expect(anywhere('Invoice'), findsNothing);
      expect(anywhere('Utilities'), findsNothing);
      await _category(tester, 'Correspondent');
      await _reveal(tester, 'School');
      expect(anywhere('ACME Corp'), findsNothing);
      await _category(tester, 'Document type');
      await _reveal(tester, 'Report');
      expect(anywhere('Bill'), findsNothing);
    });

    testWidgets('all Libraries name the Library of each option and leave out '
        'counts that cannot be told apart', (tester) async {
      await _openDocuments(tester, twoLibraries());

      await _openFilters(tester);

      Future<ListTile> tileOf(String label) async {
        await _reveal(tester, label);
        return tester.widget<ListTile>(
          find.ancestor(of: _option(label), matching: find.byType(ListTile)),
        );
      }

      final invoice = await tileOf('Invoice');
      expect((invoice.subtitle as Text?)?.data, 'Household');
      expect(invoice.trailing, isNull);
      final grades = await tileOf('Grades');
      expect((grades.subtitle as Text?)?.data, 'Family');
      expect(grades.trailing, isNull);
    });

    testWidgets('a chip names the tag of the chosen Library', (tester) async {
      await _openDocuments(tester, twoLibraries());
      await _chooseLibrary(tester, from: 'All libraries', to: 'Family');
      await _openFilters(tester);

      await _pick(tester, 'Grades');
      await _closeFilters(tester);

      expect(find.text('Any tag: Grades'), findsOneWidget);
    });

    testWidgets('with all Libraries a chip names every tag its id stands for', (
      tester,
    ) async {
      await _openDocuments(tester, twoLibraries());
      await _openFilters(tester);

      await _pick(tester, 'Invoice');
      await _closeFilters(tester);

      expect(
        find.text('Any tag: Invoice (Household) / Grades (Family)'),
        findsOneWidget,
      );
    });

    testWidgets('changing the Library drops the tag, correspondent and type '
        'filters, whose ids mean other items there', (tester) async {
      final instance = twoLibraries();
      await _openDocuments(tester, instance);
      await _chooseLibrary(tester, from: 'All libraries', to: 'Household');
      await _openFilters(tester);
      await _pick(tester, 'Invoice');
      await _category(tester, 'Correspondent');
      await _pick(tester, 'ACME Corp');
      await _category(tester, 'Document type');
      await _pick(tester, 'Bill');
      await _closeFilters(tester);

      await _chooseLibrary(tester, from: 'Household', to: 'Family');

      final query = _lastPageQuery(instance);
      expect(query['library'], '3');
      expect(query.containsKey('tags'), isFalse);
      expect(query.containsKey('correspondent'), isFalse);
      expect(query.containsKey('documentType'), isFalse);
      expect(find.text('Any tag: Grades'), findsNothing);
    });
  });

  testWidgets('approximate facet counts show a ~ prefix in the filter sheet', (
    tester,
  ) async {
    final instance = _instance()
      ..archiveMode = FakeArchiveMode.paperless
      ..facetsApproximate = true;
    await _openDocuments(tester, instance);
    await _openFilters(tester);

    await _expectCount(tester, 'Invoice', '~2');
    await _expectCount(tester, 'Tax', '~1');

    await _category(tester, 'Correspondent');
    await _expectCount(tester, 'City Council', '~2');

    await _category(tester, 'Document type');
    await _expectCount(tester, 'Letter', '~1');
  });
}

Future<void> _chooseLibrary(
  WidgetTester tester, {
  required String from,
  required String to,
}) async {
  await tester.tap(find.text(from));
  await tester.pumpAndSettle();
  await tester.tap(
    find.ancestor(of: find.text(to), matching: find.byType(MenuItemButton)),
  );
  await tester.pumpAndSettle();
}

/// Opens the date range of filter [label] and types [start] and [end] in
/// the picker's input mode.
Future<void> _pickRange(
  WidgetTester tester,
  String label,
  String start,
  String end,
) async {
  await _pick(tester, label);
  await tester.tap(find.byTooltip('Switch to input'));
  await tester.pumpAndSettle();
  await tester.enterText(find.widgetWithText(TextField, 'Start Date'), start);
  await tester.enterText(find.widgetWithText(TextField, 'End Date'), end);
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}
