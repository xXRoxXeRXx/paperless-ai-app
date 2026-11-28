import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/documents/presentation/document_list_controller.dart';
import 'package:paperless_ai/features/documents/presentation/documents_search_header.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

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

Future<void> _search(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.testTextInput.receiveAction(TextInputAction.search);
  await tester.pumpAndSettle();
}

bool _isPage(RequestOptions request) =>
    request.uri.path == '/api/documents' &&
    request.uri.queryParameters['count'] != 'false';

Map<String, String> _lastPageQuery(FakeInstance instance) =>
    instance.requests.where(_isPage).last.uri.queryParameters;

/// The [RichText] whose plain text contains [text].
Finder _richText(String text) => find.byWidgetPredicate(
  (w) => w is RichText && w.text.toPlainText().contains(text),
);

void main() {
  testWidgets('searching sends the words and shows only matching Documents', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(1, title: 'Invoice ACME'),
        FakeDocument(2, title: 'Rental contract'),
      ];
    await _openDocuments(tester, instance);
    expect(find.text('Rental contract'), findsOneWidget);

    await _search(tester, 'invoice');

    expect(_lastPageQuery(instance)['q'], 'invoice');
    expect(find.text('Invoice ACME'), findsOneWidget);
    expect(find.text('Rental contract'), findsNothing);
  });

  testWidgets('highlights in the snippet are emphasised, never HTML', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(
          1,
          title: 'Invoice ACME',
          snippet: 'Total of the <mark>invoice</mark> &amp; tax <b>due</b> &lt;now&gt;',
        ),
      ];
    await _openDocuments(tester, instance);

    await _search(tester, 'invoice');

    final snippet = _richText('Total of the invoice & tax due <now>');
    expect(snippet, findsOneWidget);
    expect(find.textContaining('<mark>'), findsNothing);
    final spans = <TextSpan>[];
    tester.widget<RichText>(snippet).text.visitChildren((span) {
      if (span is TextSpan && span.text != null) spans.add(span);
      return true;
    });
    final emphasised = spans.where(
      (s) => s.style?.fontWeight == FontWeight.bold,
    );
    expect(emphasised.map((s) => s.text), ['invoice']);
  });

  testWidgets('a search snippet takes the place of the tag names, cut to '
      'two lines', (tester) async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(
          1,
          title: 'Invoice ACME',
          tags: [5, 7],
          snippet: 'Total of the <mark>invoice</mark> for October',
        ),
      ];
    await _openDocuments(tester, instance);
    expect(find.text('Invoice · Tax'), findsOneWidget);

    await _search(tester, 'invoice');

    expect(find.text('Invoice · Tax'), findsNothing);
    final snippet = _richText('Total of the invoice for October');
    expect(snippet, findsOneWidget);
    final text = tester.widget<RichText>(snippet);
    expect(text.maxLines, 2);
    expect(text.overflow, TextOverflow.ellipsis);
  });

  testWidgets('clearing the search shows every Document again', (tester) async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(1, title: 'Invoice ACME'),
        FakeDocument(2, title: 'Rental contract'),
      ];
    await _openDocuments(tester, instance);
    await _search(tester, 'invoice');

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();

    expect(_lastPageQuery(instance).containsKey('q'), isFalse);
    expect(find.text('Rental contract'), findsOneWidget);
  });

  testWidgets('a search without results says so', (tester) async {
    final instance = FakeInstance()
      ..documents = const [FakeDocument(1, title: 'Invoice ACME')];
    await _openDocuments(tester, instance);

    await _search(tester, 'nothing like this');

    expect(find.text('No matching documents'), findsOneWidget);
  });

  group('searching for words from elsewhere', () {
    /// The ref of the Documents tab, as another screen would hold one.
    WidgetRef refOf(WidgetTester tester) =>
        tester.element(find.byType(DocumentsSearchHeader)) as WidgetRef;

    testWidgets('searches the trimmed words and keeps filters and Library', (
      tester,
    ) async {
      final instance = FakeInstance()
        ..documents = const [
          FakeDocument(1, title: 'Gas bill'),
          FakeDocument(2, title: 'Water bill'),
        ];
      await _openDocuments(tester, instance);
      final ref = refOf(tester);
      ref
          .read(documentQueryProvider.notifier)
          .update((q) => q.copyWith(correspondentIds: const [7]));

      searchDocumentsFor(ref, '  gas ');
      await tester.pumpAndSettle();

      final query = ref.read(documentQueryProvider);
      expect(query.text, 'gas');
      expect(query.correspondentIds, [7]);
      expect(_lastPageQuery(instance)['q'], 'gas');
    });

    testWidgets('switches a semantic search back to keywords', (tester) async {
      final instance = FakeInstance()
        ..documents = const [FakeDocument(1, title: 'Gas bill')]
        ..semanticSources = const [
          FakeSemanticSource(9, title: 'Electricity bill', score: 0.9),
        ];
      await _openDocuments(tester, instance);
      await tester.tap(find.byTooltip('Search by meaning'));
      await tester.pumpAndSettle();

      searchDocumentsFor(refOf(tester), 'gas');
      await tester.pumpAndSettle();

      expect(find.byTooltip('Search by meaning'), findsOneWidget);
      expect(find.text('Gas bill'), findsOneWidget);
    });
  });
}
