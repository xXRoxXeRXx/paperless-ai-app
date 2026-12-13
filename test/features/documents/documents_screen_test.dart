import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/widgets/app_search_field.dart';
import 'package:paperless_ai/core/widgets/app_thumbnail.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

import '../../support/fake_app_cache.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_preference_store.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

/// Starts connected to [instance] and opens the Document list.
Future<void> _openDocuments(
  WidgetTester tester,
  FakeInstance instance, {
  FakeAppCache? cache,
  void Function()? beforeOpening,
  Locale locale = const Locale('en'),
}) async {
  await pumpTestApp(
    tester,
    locale: locale,
    instance: instance,
    cache: cache,
    store: FakeCredentialStore(_credentials),
  );
  beforeOpening?.call();
  await tester.tap(
    find.text(locale.languageCode == 'de' ? 'Dokumente' : 'Documents'),
  );
  await tester.pumpAndSettle();
}

/// A page of the Documents list, not the Overview's recent Documents
/// (sorted by when they were added).
bool _isPage(RequestOptions request) =>
    request.uri.path == '/api/documents' &&
    request.uri.queryParameters['count'] != 'false' &&
    request.uri.queryParameters['sort'] != '-added';

void main() {
  testWidgets('shows each Document as a three-line row: the correspondent '
      'above the title, the date beside it and the tag names below, '
      'without pills', (tester) async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(
          42,
          title: 'Invoice ACME 2026-10',
          created: '2026-10-03',
          correspondent: 3,
          tags: [5, 7],
        ),
      ];

    await _openDocuments(tester, instance);

    expect(find.text('ACME Corp'), findsOneWidget);
    expect(find.text('Invoice ACME 2026-10'), findsOneWidget);
    expect(find.text('Oct 3'), findsOneWidget);
    expect(find.text('Invoice · Tax'), findsOneWidget);
    final correspondentTop = tester.getTopLeft(find.text('ACME Corp')).dy;
    final titleTop = tester.getTopLeft(find.text('Invoice ACME 2026-10')).dy;
    final tagsTop = tester.getTopLeft(find.text('Invoice · Tax')).dy;
    expect(correspondentTop, lessThan(titleTop));
    expect(titleTop, lessThan(tagsTop));
  });

  testWidgets('a long title stays on one line, ending in an ellipsis', (
    tester,
  ) async {
    const title =
        'A very long Document title that cannot possibly fit on a single '
        'line of a phone screen, not even close';
    final instance = FakeInstance()
      ..documents = const [FakeDocument(42, title: title)];

    await _openDocuments(tester, instance);

    final text = tester.widget<Text>(find.text(title));
    expect(text.maxLines, 1);
    expect(text.overflow, TextOverflow.ellipsis);
  });

  testWidgets('the date sits beside the correspondent, so a long title '
      'uses the room under it up to the edge', (tester) async {
    const title =
        'A very long Document title that cannot possibly fit on a single '
        'line of a phone screen, not even close';
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(42, title: title, created: '2026-10-03', correspondent: 3),
      ];

    await _openDocuments(tester, instance);

    final date = tester.getRect(find.text('Oct 3'));
    final correspondent = tester.getRect(find.text('ACME Corp'));
    final titleRect = tester.getRect(find.text(title));
    expect(date.center.dy, closeTo(correspondent.center.dy, 2));
    expect(titleRect.right, greaterThan(date.left));
  });

  testWidgets('the thumbnail sits vertically centred in its row', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(
          42,
          title: 'Invoice ACME 2026-10',
          created: '2026-10-03',
          correspondent: 3,
          tags: [5, 7],
        ),
      ];

    await _openDocuments(tester, instance);

    final row = find.ancestor(
      of: find.text('Invoice ACME 2026-10'),
      matching: find.byType(ListTile),
    );
    final thumbnail = find.descendant(
      of: row,
      matching: find.byType(AppThumbnail),
    );
    expect(
      tester.getCenter(thumbnail).dy,
      closeTo(tester.getCenter(row).dy, 1),
    );
  });

  testWidgets('a Document without correspondent or tags shows just its '
      'title and date', (tester) async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(42, title: 'Loose note', correspondent: null, tags: []),
      ];

    await _openDocuments(tester, instance);

    expect(find.text('Loose note'), findsOneWidget);
    expect(find.text('Oct 3'), findsOneWidget);
    expect(find.text('ACME Corp'), findsNothing);
  });

  testWidgets('a date of an earlier year shows the year too', (tester) async {
    final instance = FakeInstance()
      ..documents = const [FakeDocument(42, created: '2025-10-03')];

    await _openDocuments(tester, instance);

    expect(find.text('Oct 3, 2025'), findsOneWidget);
  });

  testWidgets('dates follow the language', (tester) async {
    final instance = FakeInstance()
      ..documents = const [FakeDocument(42, created: '2026-10-03')];

    await _openDocuments(tester, instance, locale: const Locale('de'));

    expect(find.text('3. Okt.'), findsOneWidget);
  });

  testWidgets('thumbnails load with the key only in the header and are '
      'cached', (tester) async {
    final instance = FakeInstance()..documents = const [FakeDocument(42)];
    final cache = FakeAppCache();

    await _openDocuments(tester, instance, cache: cache);

    final thumb = instance.requests.singleWhere(
      (r) => r.uri.path == '/api/documents/42/thumb',
    );
    expect(thumb.headers['x-api-key'], FakeInstance.validKey);
    expect(thumb.uri.toString(), isNot(contains(FakeInstance.validKey)));
    expect(cache.entries.keys, contains('thumb/42'));
  });

  testWidgets('scrolling loads more until the last Document', (tester) async {
    final instance = FakeInstance()
      ..documents = [for (var id = 1; id <= 30; id++) FakeDocument(id)];

    await _openDocuments(tester, instance);
    await tester.scrollUntilVisible(
      find.text('Document 30'),
      300,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();

    expect(find.text('Document 30'), findsOneWidget);
    final pages = instance.requests.where(_isPage).toList();
    expect(pages, hasLength(2));
    expect(pages.last.uri.queryParameters['cursor'], isNotNull);
  });

  testWidgets('Companion Mode page cursors never show a Document twice', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..archiveMode = FakeArchiveMode.paperless
      ..documents = [for (var id = 1; id <= 30; id++) FakeDocument(id)];

    await _openDocuments(tester, instance);
    // A new Document shifts every page by one, like in Paperless-ngx.
    instance.documents = [const FakeDocument(99), ...instance.documents];

    await tester.scrollUntilVisible(
      find.text('Document 29'),
      300,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();

    expect(find.text('Document 25'), findsOneWidget);
    expect(
      instance.requests.where(_isPage).last.uri.queryParameters['cursor'],
      'p2',
    );
  });

  testWidgets('pull to refresh shows newly added Documents', (tester) async {
    final instance = FakeInstance()..documents = const [FakeDocument(1)];
    await _openDocuments(tester, instance);
    instance.documents = const [FakeDocument(2), FakeDocument(1)];

    await tester.fling(find.text('Document 1'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();

    expect(find.text('Document 2'), findsOneWidget);
  });

  testWidgets('a failed pull to refresh keeps the Documents on screen', (
    tester,
  ) async {
    final instance = FakeInstance()..documents = const [FakeDocument(1)];
    await _openDocuments(tester, instance);
    instance.failRequest = (r) => _isPage(r) ? 503 : null;

    await tester.fling(find.text('Document 1'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();

    expect(find.text('Document 1'), findsOneWidget);
    expect(find.textContaining('Could not refresh documents.'), findsOneWidget);
  });

  testWidgets('the sort menu keeps a little room to the screen edge', (
    tester,
  ) async {
    await _openDocuments(
      tester,
      FakeInstance()..documents = const [FakeDocument(1, title: 'Banana')],
    );

    await tester.tap(find.byTooltip('Sort'));
    await tester.pumpAndSettle();

    final screen = tester.getSize(find.byType(Scaffold).first);
    for (final item in tester.widgetList(find.byType(MenuItemButton))) {
      final rect = tester.getRect(find.byWidget(item));
      expect(rect.right, lessThanOrEqualTo(screen.width - 8));
    }
  });

  testWidgets('sorting by title reorders the list', (tester) async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(1, title: 'Banana', created: '2026-03-01'),
        FakeDocument(2, title: 'Apple', created: '2026-01-01'),
        FakeDocument(3, title: 'Cherry', created: '2026-02-01'),
      ];
    await _openDocuments(tester, instance);
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('Banana'), lessThan(top('Cherry')));

    await tester.tap(find.byTooltip('Sort'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.ancestor(
        of: find.text('Title A–Z'),
        matching: find.byType(MenuItemButton),
      ),
    );
    await tester.pumpAndSettle();

    expect(top('Apple'), lessThan(top('Banana')));
    expect(top('Banana'), lessThan(top('Cherry')));
    expect(
      instance.requests.where(_isPage).last.uri.queryParameters['sort'],
      'title',
    );
  });

  testWidgets('the picked sort order is still there after a restart, and the '
      'list loads once, in that order', (tester) async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(1, title: 'Banana', created: '2026-03-01'),
        FakeDocument(2, title: 'Apple', created: '2026-01-01'),
      ];
    final preferences = FakePreferenceStore();
    Future<void> start() async {
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        preferences: preferences,
        store: FakeCredentialStore(_credentials),
      );
      await tester.tap(find.text('Documents'));
      await tester.pumpAndSettle();
    }

    await start();
    await tester.tap(find.byTooltip('Sort'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.ancestor(
        of: find.text('Title A–Z'),
        matching: find.byType(MenuItemButton),
      ),
    );
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox());
    instance.requests.clear();
    await start();

    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('Apple'), lessThan(top('Banana')));
    final pages = instance.requests.where(_isPage).toList();
    expect(pages, hasLength(1));
    expect(pages.single.uri.queryParameters['sort'], 'title');
  });

  testWidgets('an empty archive says so', (tester) async {
    final instance = FakeInstance()..documents = const [];

    await _openDocuments(tester, instance);

    expect(find.text('No documents yet'), findsOneWidget);
  });

  testWidgets('a failed load shows the reason and can be retried', (
    tester,
  ) async {
    final instance = FakeInstance()..documents = const [FakeDocument(1)];
    await _openDocuments(
      tester,
      instance,
      beforeOpening: () =>
          instance.failRequest = (r) => _isPage(r) ? 503 : null,
    );

    expect(find.text('Could not load documents'), findsOneWidget);
    expect(find.textContaining('503'), findsOneWidget);

    instance.failRequest = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('Document 1'), findsOneWidget);
  });

  testWidgets('a failed later page keeps the list and can be retried', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..documents = [for (var id = 1; id <= 30; id++) FakeDocument(id)]
      ..failRequest = (r) =>
          r.uri.queryParameters.containsKey('cursor') ? 500 : null;
    await _openDocuments(tester, instance);

    final listScrollable = find
        .descendant(
          of: find.byType(CustomScrollView),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Could not load more documents.'),
      300,
      scrollable: listScrollable,
    );
    expect(find.text('Document 25'), findsOneWidget);

    instance.failRequest = null;
    await tester.drag(listScrollable, const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Document 30'),
      300,
      scrollable: listScrollable,
    );
  });

  testWidgets('floating search bar has no Documents title, scrolls away on '
      'scroll down and returns on scroll up with a status bar scrim', (
    tester,
  ) async {
    tester.view.padding = const FakeViewPadding(top: 24);
    addTearDown(tester.view.resetPadding);
    final instance = FakeInstance()
      ..documents = [for (var id = 1; id <= 20; id++) FakeDocument(id)];

    await _openDocuments(tester, instance);

    expect(
      find.descendant(
        of: find.byType(SliverAppBar),
        matching: find.text('Documents'),
      ),
      findsNothing,
    );
    final searchBar = find.byType(AppSearchField);
    expect(searchBar, findsOneWidget);
    expect(
      find.descendant(of: searchBar, matching: find.byIcon(Icons.menu)),
      findsNothing,
    );
    expect(
      find.descendant(of: searchBar, matching: find.byIcon(Icons.search)),
      findsNothing,
    );
    expect(
      tester
          .widget<TextField>(
            find.descendant(of: searchBar, matching: find.byType(TextField)),
          )
          .textAlign,
      TextAlign.center,
    );
    final initialTop = tester.getTopLeft(searchBar).dy;

    final scrimFinder = find.byKey(const Key('documents-status-bar-scrim'));
    expect(scrimFinder, findsOneWidget);
    final scrimColor = tester.widget<ColoredBox>(scrimFinder).color;
    expect(scrimColor.a, greaterThan(0));
    expect(scrimColor.a, lessThan(1));

    final listScrollable = find
        .descendant(
          of: find.byType(CustomScrollView),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.drag(listScrollable, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(searchBar, findsNothing);

    await tester.timedDrag(
      listScrollable,
      const Offset(0, 120),
      const Duration(milliseconds: 200),
    );
    await tester.pumpAndSettle();
    expect(searchBar, findsOneWidget);
    expect(tester.getTopLeft(searchBar).dy, closeTo(initialTop, 1));
  });

  testWidgets('grid, sort and filter icons sit right-aligned and vertically '
      'centred with the All libraries chip above the list', (tester) async {
    final instance = FakeInstance()..documents = const [FakeDocument(1)];
    await _openDocuments(tester, instance);

    final chip = tester.getRect(find.text('All libraries'));
    final grid = tester.getRect(find.byTooltip('Grid view'));
    final sort = tester.getRect(find.byTooltip('Sort'));
    final filter = tester.getRect(find.byTooltip('Filters'));
    final firstDoc = tester.getRect(find.text('Document 1'));

    expect(grid.center.dy, closeTo(chip.center.dy, 2));
    expect(sort.center.dy, closeTo(chip.center.dy, 2));
    expect(filter.center.dy, closeTo(chip.center.dy, 2));
    expect(chip.right, lessThan(grid.left));
    expect(grid.right, lessThanOrEqualTo(sort.left));
    expect(sort.right, lessThanOrEqualTo(filter.left));
    expect(filter.bottom, lessThanOrEqualTo(firstDoc.top));
  });

  testWidgets('tapping a Document opens it', (tester) async {
    final instance = FakeInstance()..documents = const [FakeDocument(42)];
    await _openDocuments(tester, instance);

    await tester.tap(find.text('Document 42'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Document 42'), findsOneWidget);
    expect(find.byTooltip('Details'), findsOneWidget);
  });
}
