import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:pdf/pdf.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/fake_print_service.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
  apiKey: FakeNgxInstance.validToken,
  instanceType: InstanceType.paperlessNgx,
);

/// Invoice (5) on 1 and 2, Tax (7) on 2.
FakeNgxInstance _instance() => FakeNgxInstance()
  ..tags = const [
    FakeNgxItem(id: 5, name: 'Invoice'),
    FakeNgxItem(id: 7, name: 'Tax'),
  ]
  ..correspondents = const [FakeNgxItem(id: 3, name: 'ACME Corp')]
  ..documentTypes = const [FakeNgxItem(id: 1, name: 'Bill')]
  ..documents = [
    FakeNgxDocument(
      id: 1,
      title: 'ACME bill',
      tags: [5],
      correspondent: 3,
      documentType: 1,
      created: '2026-03-10',
    ),
    FakeNgxDocument(
      id: 2,
      title: 'Tax bill',
      tags: [5, 7],
      created: '2026-06-10',
    ),
    FakeNgxDocument(id: 3, title: 'Council letter', created: '2026-09-10'),
  ];

Future<void> _openDocuments(
  WidgetTester tester,
  FakeNgxInstance ngx, {
  FakePrintService? print,
}) async {
  await pumpTestApp(
    tester,
    locale: const Locale('en'),
    httpAdapter: ngx,
    print: print,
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

Finder _option(String label) =>
    find.descendant(of: find.byType(BottomSheet), matching: find.text(label));

Map<String, String> _lastListQuery(FakeNgxInstance ngx) => ngx.requests
    .where(
      (r) =>
          r.uri.path == '/api/documents/' &&
          r.uri.queryParameters['page_size'] != '1',
    )
    .last
    .uri
    .queryParameters;

void main() {
  testWidgets('list, search, filter, open the details and the PDF on a '
      'Paperless-ngx Account', (tester) async {
    final ngx = _instance();
    await _openDocuments(tester, ngx);

    // List.
    expect(find.text('ACME bill'), findsOneWidget);
    expect(find.text('Tax bill'), findsOneWidget);
    expect(find.text('Council letter'), findsOneWidget);
    expect(_lastListQuery(ngx)['ordering'], '-created');

    // Search.
    await _search(tester, 'bill');
    expect(_lastListQuery(ngx)['query'], 'bill');
    expect(find.text('Council letter'), findsNothing);
    expect(find.text('ACME bill'), findsOneWidget);

    // Filter: the counts are exact for the search too.
    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    Finder count(String option, String text) => find.descendant(
      of: find.ancestor(of: _option(option), matching: find.byType(ListTile)),
      matching: find.text(text),
    );
    expect(count('Tax', '1'), findsOneWidget);
    expect(count('Invoice', '2'), findsOneWidget);
    expect(find.textContaining('~'), findsNothing);
    await tester.tap(_option('Tax'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(_lastListQuery(ngx)['tags__id__all'], '7');
    expect(find.text('ACME bill'), findsNothing);
    expect(find.text('Tax bill'), findsOneWidget);

    // Detail and PDF.
    await tester.tap(find.text('Tax bill'));
    await tester.pumpAndSettle();
    expect(find.byType(PdfViewer), findsOneWidget);
    expect(
      ngx.requests.map((r) => r.uri.path),
      containsAll(['/api/documents/2/', '/api/documents/2/download/']),
    );
    for (final request in ngx.requests) {
      expect(
        request.headers['authorization'],
        'Token ${FakeNgxInstance.validToken}',
      );
    }
  });

  testWidgets('the details name the correspondent, type and tags', (
    tester,
  ) async {
    await _openDocuments(tester, _instance());
    await tester.tap(find.text('ACME bill'));
    await tester.pumpAndSettle();

    tester.view.physicalSize = Size(
      tester.view.physicalSize.width,
      tester.view.physicalSize.height * 4,
    );
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Details'));
    await tester.pumpAndSettle();

    expect(find.text('ACME Corp'), findsOneWidget);
    expect(find.text('Bill'), findsOneWidget);
    expect(find.text('Invoice'), findsOneWidget);
  });

  testWidgets('a Document without an archived PDF opens its original image', (
    tester,
  ) async {
    final ngx = FakeNgxInstance()
      ..documents = [
        FakeNgxDocument(
          id: 9,
          title: 'Receipt photo',
          mimeType: 'image/png',
          hasArchive: false,
        ),
      ];
    await _openDocuments(tester, ngx);
    await tester.tap(find.text('Receipt photo'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('document-image-viewer')), findsOneWidget);
    expect(find.byType(PdfViewer), findsNothing);
  });

  testWidgets('prints a Document of a Paperless-ngx Account from the detail '
      'overflow menu', (tester) async {
    final print = FakePrintService();
    final ngx = _instance();
    await _openDocuments(tester, ngx, print: print);
    await tester.tap(find.text('Council letter'));
    await tester.pumpAndSettle();
    final requestsBefore = ngx.requests.length;

    await tester.tap(find.byTooltip('More actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Print'));
    await tester.pumpAndSettle();

    final job = print.jobs.single;
    expect(job.name, 'Council letter');
    expect(await job.layout(PdfPageFormat.a4), FakeNgxInstance.fileBytes(3));
    expect(ngx.requests, hasLength(requestsBefore), reason: 'no new traffic');
  });
}
