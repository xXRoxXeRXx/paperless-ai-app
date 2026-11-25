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

/// Taps the filter option [label] in the open filter sheet.
Future<void> _pick(WidgetTester tester, String label) async {
  final option = find.descendant(
    of: find.byType(BottomSheet),
    matching: find.text(label),
  );
  await tester.ensureVisible(option);
  await tester.tap(option);
  await tester.pumpAndSettle();
}

/// The count shown next to the filter option [label].
Finder _countOf(String label, String count) => find.descendant(
  of: find.ancestor(
    of: find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text(label),
    ),
    matching: find.byType(ListTile),
  ),
  matching: find.text(count),
);

bool _isPage(RequestOptions request) =>
    request.uri.path == '/api/documents' &&
    request.uri.queryParameters['count'] != 'false';

Map<String, String> _lastPageQuery(FakeInstance instance) =>
    instance.requests.where(_isPage).last.uri.queryParameters;

void main() {
  testWidgets('tag options show counts and picking one narrows the list', (
    tester,
  ) async {
    final instance = _instance();
    await _openDocuments(tester, instance);

    await _openFilters(tester);
    expect(_countOf('Invoice', '2'), findsOneWidget);
    expect(_countOf('Tax', '1'), findsOneWidget);

    await _pick(tester, 'Invoice');
    await _closeFilters(tester);

    expect(_lastPageQuery(instance)['tags'], '5');
    expect(find.text('ACME bill'), findsOneWidget);
    expect(find.text('Tax bill'), findsOneWidget);
    expect(find.text('Council letter'), findsNothing);
    expect(find.text('Any tag: Invoice'), findsOneWidget);
  });
}
