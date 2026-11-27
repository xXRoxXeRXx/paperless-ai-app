import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/app/router.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/widgets/app_button.dart';
import 'package:paperless_ai/core/widgets/app_card.dart';
import 'package:paperless_ai/core/widgets/app_frame.dart';
import 'package:paperless_ai/core/widgets/app_list_item.dart';
import 'package:paperless_ai/core/widgets/app_pill.dart';
import 'package:paperless_ai/core/widgets/app_segmented_list.dart';
import 'package:paperless_ai/core/widgets/app_tag_chip.dart';
import 'package:paperless_ai/core/widgets/app_tonal_icon.dart';
import 'package:paperless_ai/features/chat/presentation/document_chat_screen.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_share_service.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

/// Starts connected to [instance], opens the Document list and taps the
/// Document titled [title].
Future<void> _openDocument(
  WidgetTester tester,
  FakeInstance instance, {
  required String title,
  FakeAppCache? cache,
  FakeShareService? share,
  Locale locale = const Locale('en'),
}) async {
  await pumpTestApp(
    tester,
    locale: locale,
    instance: instance,
    cache: cache,
    share: share,
    store: FakeCredentialStore(_credentials),
  );
  await tester.tap(
    find.text(locale.languageCode == 'de' ? 'Dokumente' : 'Documents'),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(title));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a malformed Document id opens the list, not a Document', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..documents = const [FakeDocument(0, title: 'Zero')];
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: FakeCredentialStore(_credentials),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );

    container.read(routerProvider).go('${AppRoutes.documents}/not-a-number');
    await tester.pumpAndSettle();

    expect(
      instance.requests.where(
        (r) =>
            r.uri.path == '/api/documents/0' ||
            r.uri.path == '/api/documents/0/file',
      ),
      isEmpty,
    );
    expect(find.text('Zero'), findsOneWidget);
    expect(find.text('Details'), findsNothing);
  });

  testWidgets('shows title, dates, correspondent, type, tags, pages and '
      'Processing Status', (tester) async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(
          42,
          title: 'Invoice ACME 2026-10',
          created: '2026-10-03',
          added: '2026-10-04T08:12:00.000Z',
          correspondent: 3,
          documentType: 1,
          tags: [5, 7],
          pageCount: 4,
          status: 'failed',
        ),
      ];

    await _openDocument(tester, instance, title: 'Invoice ACME 2026-10');
    await tester.tap(find.text('Details'));
    await tester.pumpAndSettle();

    expect(find.text('Invoice ACME 2026-10'), findsWidgets);
    expect(find.text('Oct 3, 2026'), findsOneWidget);
    expect(find.text('Oct 4, 2026'), findsOneWidget);
    expect(find.text('ACME Corp'), findsOneWidget);
    expect(find.text('Bill'), findsOneWidget);
    expect(find.text('Invoice'), findsOneWidget);
    expect(find.text('Tax'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('Processing failed'), findsOneWidget);
  });

  /// The row of the details labelled [label], found by its label.
  Finder detailRow(String label) =>
      find.ancestor(of: find.text(label), matching: find.byType(AppListItem));

  /// Whether the details row labelled [label] shows [value] under it.
  void expectRow(String label, String value) => expect(
    find.descendant(of: detailRow(label), matching: find.text(value)),
    findsOneWidget,
    reason: '$label row shows $value',
  );

  testWidgets('the details are segmented list rows: each label with its '
      'value below, in a tonal icon', (tester) async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(
          42,
          title: 'Invoice ACME 2026-10',
          created: '2026-10-03',
          added: '2026-10-04T08:12:00.000Z',
          correspondent: 3,
          documentType: 1,
          tags: [5, 7],
          pageCount: 4,
          status: 'processed',
        ),
      ];

    await _openDocument(tester, instance, title: 'Invoice ACME 2026-10');
    await tester.tap(find.text('Details'));
    await tester.pumpAndSettle();

    expectRow('Title', 'Invoice ACME 2026-10');
    expectRow('Document ID', '#42');
    expectRow('Correspondent', 'ACME Corp');
    expectRow('Document type', 'Bill');
    expectRow('Library', 'Household');
    expectRow('Created', 'Oct 3, 2026');
    expectRow('Added', 'Oct 4, 2026');
    expectRow('Pages', '4');
    expectRow('Processing Status', 'Processed');
    for (final label in ['Title', 'Correspondent', 'Created', 'Tags']) {
      expect(
        find.descendant(
          of: detailRow(label),
          matching: find.byType(AppTonalIcon),
        ),
        findsOneWidget,
        reason: '$label row has a tonal icon',
      );
    }
    expect(find.byType(AppSegmentedList), findsWidgets);
    expect(find.byType(AppCard), findsNothing);
    expect(find.byType(AppPill), findsNothing);
  });

  testWidgets('a missing value shows a dash, and a failed Processing Status '
      'is marked as an error', (tester) async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(
          42,
          title: 'Contract',
          correspondent: null,
          tags: [],
          status: 'failed',
        ),
      ];

    await _openDocument(tester, instance, title: 'Contract');
    await tester.tap(find.text('Details'));
    await tester.pumpAndSettle();

    expectRow('Correspondent', '–');
    expectRow('Tags', '–');
    final status = tester.widget<AppTonalIcon>(
      find.descendant(
        of: detailRow('Processing Status'),
        matching: find.byType(AppTonalIcon),
      ),
    );
    expect(status.tone, AppIconTone.error);
  });

  testWidgets('without Libraries the details show no Library row', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..builtinHasLibraries = false
      ..documents = const [FakeDocument(42, title: 'Contract')];

    await _openDocument(tester, instance, title: 'Contract');
    await tester.tap(find.text('Details'));
    await tester.pumpAndSettle();

    expect(find.text('Library'), findsNothing);
  });

  testWidgets('tags are chips, each with a dot in its own colour', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(42, title: 'Contract', tags: [5, 7]),
      ];

    await _openDocument(tester, instance, title: 'Contract');
    await tester.tap(find.text('Details'));
    await tester.pumpAndSettle();

    final tags = detailRow('Tags');
    final invoice = tester.widget<AppTagChip>(
      find.descendant(
        of: tags,
        matching: find.widgetWithText(AppTagChip, 'Invoice'),
      ),
    );
    final tax = tester.widget<AppTagChip>(
      find.descendant(
        of: tags,
        matching: find.widgetWithText(AppTagChip, 'Tax'),
      ),
    );
    expect(invoice.color, const Color(0xFFA6CEE3));
    expect(tax.color, const Color(0xFF1F78B4));
    expect(find.byType(Chip), findsNWidgets(2));
  });

  group('the details card actions', () {
    Future<void> openDetails(
      WidgetTester tester,
      FakeInstance instance, {
      FakeShareService? share,
    }) async {
      await _openDocument(tester, instance, title: 'Contract', share: share);
      await tester.tap(find.text('Details'));
      await tester.pumpAndSettle();
    }

    Future<void> tapAction(WidgetTester tester, String label) async {
      final action = find.widgetWithText(AppButton, label);
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pumpAndSettle();
    }

    FakeInstance contract() =>
        FakeInstance()..documents = const [FakeDocument(42, title: 'Contract')];

    testWidgets('start a Document Chat', (tester) async {
      await openDetails(tester, contract());

      await tapAction(tester, 'Ask about this document');

      expect(
        find.byWidgetPredicate(
          (w) => w is DocumentChatScreen && w.documentId == 42,
        ),
        findsOneWidget,
      );
    });

    testWidgets('share the file and open it in another app', (tester) async {
      final share = FakeShareService();
      await openDetails(tester, contract(), share: share);

      await tapAction(tester, 'Share');
      await tapAction(tester, 'Open in another app');

      expect(share.shared, hasLength(1));
      expect(share.opened, hasLength(1));
    });

    testWidgets('offer no Document Chat to a key without the chat '
        'permission', (tester) async {
      final instance = contract()
        ..keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'read'});
      await openDetails(tester, instance);

      expect(
        find.widgetWithText(AppButton, 'Ask about this document'),
        findsNothing,
      );
      expect(find.widgetWithText(AppButton, 'Share'), findsOneWidget);
    });
  });

  testWidgets('a PDF opens in the PDF viewer', (tester) async {
    final instance = FakeInstance()
      ..documents = const [FakeDocument(42, title: 'Contract')];

    await _openDocument(tester, instance, title: 'Contract');

    expect(find.byType(PdfViewer), findsOneWidget);
    expect(find.byKey(const ValueKey('document-image-viewer')), findsNothing);
  });

  testWidgets('the file sits on a plain rounded surface, not a frame', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..documents = const [FakeDocument(42, title: 'Contract')];

    await _openDocument(tester, instance, title: 'Contract');

    expect(find.byType(AppFrame), findsNothing);
    final surface = tester.widget<Material>(
      find.byKey(const ValueKey('document-file-surface')),
    );
    final colors = Theme.of(tester.element(find.byType(PdfViewer))).colorScheme;
    expect(surface.color, colors.surfaceContainer);
    expect(surface.shape, isA<RoundedRectangleBorder>());
    expect((surface.shape! as RoundedRectangleBorder).side, BorderSide.none);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('document-file-surface')),
        matching: find.byType(PdfViewer),
      ),
      findsOneWidget,
    );
  });

  testWidgets('an image opens in the image viewer', (tester) async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(7, title: 'Receipt photo', mimeType: 'image/png'),
      ];

    await _openDocument(tester, instance, title: 'Receipt photo');

    expect(find.byKey(const ValueKey('document-image-viewer')), findsOneWidget);
    expect(find.byType(PdfViewer), findsNothing);
  });

  testWidgets('the file is fetched with the key only in the header', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..documents = const [FakeDocument(42, title: 'Contract')];

    await _openDocument(tester, instance, title: 'Contract');

    final request = instance.requests.singleWhere(
      (r) => r.uri.path == '/api/documents/42/file',
    );
    expect(request.headers['x-api-key'], FakeInstance.validKey);
    expect(request.uri.toString(), isNot(contains(FakeInstance.validKey)));
  });

  testWidgets('a file without a usable name is shared under a translated '
      'fallback name', (tester) async {
    final share = FakeShareService();
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(42, title: 'Vertrag', originalFileName: ' .pdf'),
      ];

    await _openDocument(
      tester,
      instance,
      title: 'Vertrag',
      share: share,
      locale: const Locale('de'),
    );
    await tester.tap(find.byTooltip('Teilen'));
    await tester.pumpAndSettle();

    expect(share.shared.single.name, 'Dokument-42.pdf');
  });

  testWidgets('share hands the file to the share sheet, named after the '
      'upload with the type that was served', (tester) async {
    final share = FakeShareService();
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(42, title: 'Contract', originalFileName: 'scan 01.jpg'),
      ];

    await _openDocument(tester, instance, title: 'Contract', share: share);
    await tester.tap(find.byTooltip('Share'));
    await tester.pumpAndSettle();

    final file = share.shared.single;
    expect(file.name, 'scan 01.pdf');
    expect(file.mimeType, 'application/pdf');
    expect(file.bytes, FakeInstance.fileBytes(instance.documents.single));
  });

  testWidgets('"open in another app" hands the file over', (tester) async {
    final share = FakeShareService();
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(7, title: 'Receipt photo', mimeType: 'image/png'),
      ];

    await _openDocument(tester, instance, title: 'Receipt photo', share: share);
    await tester.tap(find.byTooltip('Open in another app'));
    await tester.pumpAndSettle();

    expect(share.opened.single.mimeType, 'image/png');
    expect(share.opened.single.name, 'scan_7.png');
  });

  testWidgets('says so when no app can open the file', (tester) async {
    final share = FakeShareService()..hasAppToOpen = false;
    final instance = FakeInstance()
      ..documents = const [FakeDocument(42, title: 'Contract')];

    await _openDocument(tester, instance, title: 'Contract', share: share);
    await tester.tap(find.byTooltip('Open in another app'));
    await tester.pumpAndSettle();

    expect(
      find.text('No app on this device can open this file.'),
      findsOneWidget,
    );
  });

  testWidgets('a file that fails to load shows an error and can be '
      'retried', (tester) async {
    var fail = true;
    final instance = FakeInstance()
      ..documents = const [FakeDocument(42, title: 'Contract')]
      ..failRequest = (r) => fail && r.uri.path.endsWith('/file') ? 500 : null;

    await _openDocument(tester, instance, title: 'Contract');

    expect(find.text('Could not load the file'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.byType(PdfViewer), findsOneWidget);
  });

  testWidgets('details that fail to load show an error', (tester) async {
    final instance = FakeInstance()
      ..documents = const [FakeDocument(42, title: 'Contract')]
      ..failRequest = (r) => r.uri.path == '/api/documents/42' ? 500 : null;

    await _openDocument(tester, instance, title: 'Contract');
    await tester.tap(find.text('Details'));
    await tester.pumpAndSettle();

    expect(find.text('Could not load the document'), findsOneWidget);
  });

  testWidgets('a recently opened file opens again without fetching it', (
    tester,
  ) async {
    final cache = FakeAppCache();
    final instance = FakeInstance()
      ..documents = const [FakeDocument(42, title: 'Contract')];

    await _openDocument(tester, instance, title: 'Contract', cache: cache);
    await tester.pageBack();
    await tester.pumpAndSettle();
    instance.requests.clear();
    await tester.tap(find.text('Contract'));
    await tester.pumpAndSettle();

    expect(cache.entries.keys, contains('file/42'));
    expect(
      instance.requests.where((r) => r.uri.path.endsWith('/file')),
      isEmpty,
    );
    expect(find.byType(PdfViewer), findsOneWidget);
  });
}
