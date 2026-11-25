import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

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
          snippet:
              'Total of the <mark>invoice</mark> &amp; tax <b>due</b> &lt;now&gt;',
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

  testWidgets('clearing the search shows every Document again', (
    tester,
  ) async {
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
}
