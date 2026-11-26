import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/widgets/app_pill.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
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
  testWidgets('shows each Document with title, date, and the correspondent '
      'and tags as pills', (tester) async {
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

    expect(find.text('Invoice ACME 2026-10'), findsOneWidget);
    expect(find.text('Oct 3, 2026'), findsOneWidget);
    expect(find.widgetWithText(AppPill, 'ACME Corp'), findsOneWidget);
    expect(find.widgetWithText(AppPill, 'Invoice'), findsOneWidget);
    expect(find.widgetWithText(AppPill, 'Tax'), findsOneWidget);
  });

  testWidgets('dates follow the language', (tester) async {
    final instance = FakeInstance()
      ..documents = const [FakeDocument(42, created: '2026-10-03')];

    await _openDocuments(tester, instance, locale: const Locale('de'));

    expect(find.textContaining('3. Okt. 2026'), findsOneWidget);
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
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();

    expect(find.text('Document 30'), findsOneWidget);
    final pages = instance.requests.where(_isPage).toList();
    expect(pages, hasLength(2));
    expect(pages.last.uri.queryParameters['cursor'], isNotNull);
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
        matching: find.byWidgetPredicate((w) => w is CheckedPopupMenuItem),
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

    await tester.scrollUntilVisible(
      find.text('Could not load more documents.'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Document 25'), findsOneWidget);

    instance.failRequest = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Document 30'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
  });

  testWidgets('tapping a Document opens it', (tester) async {
    final instance = FakeInstance()..documents = const [FakeDocument(42)];
    await _openDocuments(tester, instance);

    await tester.tap(find.text('Document 42'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Document 42'), findsOneWidget);
    expect(find.byTooltip('Share'), findsOneWidget);
  });
}
