import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';
import 'package:paperless_ai/app/router.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/widgets/app_button.dart';
import 'package:paperless_ai/core/widgets/app_list_item.dart';
import 'package:paperless_ai/core/widgets/app_segmented_list.dart';
import 'package:paperless_ai/core/widgets/app_selectable_area.dart';
import 'package:paperless_ai/core/widgets/app_tag_chip.dart';
import 'package:paperless_ai/core/widgets/app_tonal_icon.dart';
import 'package:paperless_ai/features/chat/data/chat_message.dart';
import 'package:paperless_ai/features/chat/data/saved_chat.dart';
import 'package:paperless_ai/features/chat/presentation/document_chat_screen.dart';
import 'package:paperless_ai/features/documents/data/document_file.dart';
import 'package:paperless_ai/features/documents/presentation/document_detail_controller.dart';
import 'package:pdf/pdf.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../support/fake_app_cache.dart';
import '../../support/fake_chat_history_store.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_link_opener.dart';
import '../../support/fake_print_service.dart';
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
  FakePrintService? print,
  FakeChatHistoryStore? history,
  FakeLinkOpener? links,
  Locale locale = const Locale('en'),
}) async {
  await pumpTestApp(
    tester,
    locale: locale,
    instance: instance,
    cache: cache,
    share: share,
    print: print,
    history: history,
    links: links,
    store: FakeCredentialStore(_credentials),
  );
  await tester.tap(
    find.text(locale.languageCode == 'de' ? 'Dokumente' : 'Documents'),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(title));
  await tester.pumpAndSettle();
}

/// Opens the Details sheet from the app bar, on a surface tall enough
/// that the sheet lays out all its rows at once.
Future<void> _openDetails(WidgetTester tester) async {
  tester.view.physicalSize = Size(
    tester.view.physicalSize.width,
    tester.view.physicalSize.height * 4,
  );
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Details'));
  await tester.pumpAndSettle();
}

/// Runs [label] from the app bar's overflow menu.
Future<void> _runMenuAction(WidgetTester tester, String label) async {
  await tester.tap(find.byTooltip('More actions'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  // Every test here is leak tracked, such as for the TextPainter that
  // measures the Document text preview.
  LeakTesting.enable();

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
    expect(find.byTooltip('Details'), findsNothing);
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
    await _openDetails(tester);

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
    await _openDetails(tester);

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
    expect(find.byType(AppListSegment), findsWidgets);
    expect(find.byType(Card), findsNothing);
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
    await _openDetails(tester);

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
    await _openDetails(tester);

    expect(find.text('Library'), findsNothing);
  });

  group('Custom Fields', () {
    const fields = [
      FakeCustomField(1, 'Customer number', 'string'),
      FakeCustomField(2, 'Amount', 'monetary', defaultCurrency: 'EUR'),
      FakeCustomField(3, 'Paid', 'boolean'),
      FakeCustomField(
        4,
        'Priority',
        'select',
        selectOptions: [
          {'id': 'a1', 'label': 'High'},
          {'id': 'b2', 'label': 'Low'},
        ],
      ),
      FakeCustomField(5, 'Due', 'date'),
      FakeCustomField(6, 'Portal', 'url'),
    ];

    testWidgets('show each value under its field name, formatted by type', (
      tester,
    ) async {
      final instance = FakeInstance()
        ..customFields = fields
        ..documents = const [
          FakeDocument(
            42,
            title: 'Contract',
            customFields: {
              1: 'C-1017',
              2: 'EUR1234.50',
              3: true,
              4: 'b2',
              5: '2026-11-30',
              6: null,
            },
          ),
        ];

      await _openDocument(tester, instance, title: 'Contract');
      await _openDetails(tester);

      expectRow('Customer number', 'C-1017');
      expectRow('Amount', '€1,234.50');
      expectRow('Paid', 'Yes');
      expectRow('Priority', 'Low');
      expectRow('Due', 'Nov 30, 2026');
      expectRow('Portal', '–');
    });

    testWidgets('read in German', (tester) async {
      final instance = FakeInstance()
        ..customFields = fields
        ..documents = const [
          FakeDocument(
            42,
            title: 'Contract',
            customFields: {2: 'EUR1234.50', 3: false},
          ),
        ];

      await _openDocument(
        tester,
        instance,
        title: 'Contract',
        locale: const Locale('de'),
      );
      await _openDetails(tester);

      expectRow('Amount', '1.234,50\u00a0€');
      expectRow('Paid', 'Nein');
    });

    testWidgets('a value without a known definition still shows, named by '
        'its id', (tester) async {
      final instance = FakeInstance()
        ..documents = const [
          FakeDocument(42, title: 'Contract', customFields: {9: 'kept'}),
        ];

      await _openDocument(tester, instance, title: 'Contract');
      await _openDetails(tester);

      expectRow('Custom field #9', 'kept');
    });

    testWidgets('a Document without Custom Fields shows none of the fields', (
      tester,
    ) async {
      final instance = FakeInstance()
        ..customFields = fields
        ..documents = const [FakeDocument(42, title: 'Contract')];

      await _openDocument(tester, instance, title: 'Contract');
      await _openDetails(tester);

      expect(find.text('Customer number'), findsNothing);
      expect(find.text('Amount'), findsNothing);
      expect(find.textContaining('Custom field'), findsNothing);
    });

    testWidgets("use the definition of the Document's Library", (tester) async {
      final instance = FakeInstance()
        ..customFields = const [
          FakeCustomField(1, 'Elsewhere', 'string', libraryId: 3),
          FakeCustomField(1, 'Here', 'string', libraryId: 1),
        ]
        ..documents = const [
          FakeDocument(
            42,
            title: 'Contract',
            libraryId: 1,
            customFields: {1: 'value'},
          ),
        ];

      await _openDocument(tester, instance, title: 'Contract');
      await _openDetails(tester);

      expectRow('Here', 'value');
      expect(find.text('Elsewhere'), findsNothing);
    });

    testWidgets('a link opens in the browser', (tester) async {
      final links = FakeLinkOpener();
      final instance = FakeInstance()
        ..customFields = fields
        ..documents = const [
          FakeDocument(
            42,
            title: 'Contract',
            customFields: {6: 'https://portal.example.com/c/1017'},
          ),
        ];

      await _openDocument(tester, instance, title: 'Contract', links: links);
      await _openDetails(tester);

      expectRow('Portal', 'https://portal.example.com/c/1017');
      await tester.tap(
        find.descendant(
          of: detailRow('Portal'),
          matching: find.byTooltip('Open link'),
        ),
      );
      await tester.pumpAndSettle();

      expect(links.opened, [Uri.parse('https://portal.example.com/c/1017')]);
    });

    testWidgets('a value that is no web link shows as text without an open '
        'button', (tester) async {
      final instance = FakeInstance()
        ..customFields = fields
        ..documents = const [
          FakeDocument(
            42,
            title: 'Contract',
            customFields: {6: 'intent://portal.example.com/#Intent;end'},
          ),
        ];

      await _openDocument(tester, instance, title: 'Contract');
      await _openDetails(tester);

      expectRow('Portal', 'intent://portal.example.com/#Intent;end');
      expect(
        find.descendant(
          of: detailRow('Portal'),
          matching: find.byTooltip('Open link'),
        ),
        findsNothing,
      );
    });

    testWidgets('values are selectable so they can be copied', (tester) async {
      final instance = FakeInstance()
        ..customFields = fields
        ..documents = const [
          FakeDocument(
            42,
            title: 'Contract',
            customFields: {1: 'C-1017', 6: 'https://portal.example.com/c/1017'},
          ),
        ];

      await _openDocument(tester, instance, title: 'Contract');
      await _openDetails(tester);

      for (final value in ['C-1017', 'https://portal.example.com/c/1017']) {
        expect(
          find.ancestor(
            of: find.text(value),
            matching: find.byType(AppSelectableArea),
          ),
          findsOneWidget,
          reason: '$value is selectable',
        );
      }
    });
  });

  testWidgets('tags are assist chips, each with a dot in its own colour', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(42, title: 'Contract', tags: [5, 7]),
      ];

    await _openDocument(tester, instance, title: 'Contract');
    await _openDetails(tester);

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
    expect(find.byType(ActionChip), findsNWidgets(2));
  });

  testWidgets('tapping a tag closes the Details and lists the Documents with '
      'that tag', (tester) async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(42, title: 'Contract', tags: [5, 7]),
        FakeDocument(43, title: 'Receipt', tags: [7]),
      ];

    await _openDocument(tester, instance, title: 'Contract');
    await _openDetails(tester);
    instance.requests.clear();

    await tester.tap(find.widgetWithText(AppTagChip, 'Invoice'));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    final page = instance.requests.lastWhere(
      (r) =>
          r.uri.path == '/api/documents' &&
          r.uri.queryParameters['count'] != 'false',
    );
    expect(page.uri.queryParameters['tags'], '5');
    expect(find.text('Contract'), findsOneWidget);
    expect(find.text('Receipt'), findsNothing);
  });

  testWidgets('the Details open in a sheet from the app bar, with the '
      'metadata only and no actions', (tester) async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(42, title: 'Contract', tags: [5]),
      ];

    await _openDocument(tester, instance, title: 'Contract');
    expect(find.byType(BottomSheet), findsNothing);
    await _openDetails(tester);

    final sheet = find.byType(BottomSheet);
    expect(sheet, findsOneWidget);
    Finder inSheet(Finder f) => find.descendant(of: sheet, matching: f);
    expect(inSheet(find.text('Document ID')), findsOneWidget);
    expect(inSheet(find.widgetWithText(AppTagChip, 'Invoice')), findsOneWidget);
    expect(inSheet(find.byType(AppButton)), findsNothing);
    expect(inSheet(find.text('Share')), findsNothing);
    expect(inSheet(find.text('Ask about this document')), findsNothing);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(PdfViewer), findsOneWidget);
  });

  testWidgets('there is no File/Details switch: the file is always shown', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..documents = const [FakeDocument(42, title: 'Contract')];

    await _openDocument(tester, instance, title: 'Contract');

    expect(find.byType(SegmentedButton<Object>), findsNothing);
    expect(find.text('File'), findsNothing);
    expect(find.text('Details'), findsNothing);
    expect(find.byType(PdfViewer), findsOneWidget);
  });

  group('the app bar actions', () {
    FakeInstance contract() =>
        FakeInstance()..documents = const [FakeDocument(42, title: 'Contract')];

    testWidgets('start a Document Chat', (tester) async {
      await _openDocument(tester, contract(), title: 'Contract');

      await tester.tap(find.byTooltip('Ask about this document'));
      await tester.pumpAndSettle();

      expect(
        find.byWidgetPredicate(
          (w) => w is DocumentChatScreen && w.documentId == 42,
        ),
        findsOneWidget,
      );
    });

    testWidgets('share the file and open it in another app from the '
        'overflow menu', (tester) async {
      final share = FakeShareService();
      await _openDocument(tester, contract(), title: 'Contract', share: share);

      await _runMenuAction(tester, 'Share');
      await _runMenuAction(tester, 'Open in another app');

      expect(share.shared, hasLength(1));
      expect(share.opened, hasLength(1));
    });

    testWidgets('the overflow menu items lead with their icons', (
      tester,
    ) async {
      await _openDocument(tester, contract(), title: 'Contract');
      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();

      Finder item(String label) => find.ancestor(
        of: find.text(label),
        matching: find.byType(MenuItemButton),
      );
      expect(
        find.descendant(
          of: item('Share'),
          matching: find.byIcon(Icons.share_outlined),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: item('Open in another app'),
          matching: find.byIcon(Icons.open_in_new),
        ),
        findsOneWidget,
      );
    });

    group('on a phone', () {
      const title = 'Angebot zur Ratenzahlung der Abmahnkosten vom März';

      /// A PDF with two notes on an Instance that offers every action.
      FakeInstance everyAction() => FakeInstance()
        ..version = '4.8.1'
        ..documents = const [FakeDocument(42, title: title)]
        ..noteRecords[42] = [
          {'id': 1, 'text': 'Paid', 'createdAt': 1732800000000},
          {'id': 2, 'text': 'Filed', 'createdAt': 1732800000000},
        ];

      Future<void> openOnPhone(WidgetTester tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(412, 915);
        addTearDown(tester.view.reset);
        await _openDocument(tester, everyAction(), title: title);
      }

      testWidgets('the title keeps at least two fifths of the app bar', (
        tester,
      ) async {
        await openOnPhone(tester);

        final titleText = find.descendant(
          of: find.byType(AppBar),
          matching: find.text(title),
        );
        expect(
          tester.getSize(titleText).width,
          greaterThanOrEqualTo(412 * 0.4),
        );
      });

      testWidgets('Ask and Details stay icons; Search and Notes, with their '
          'count, move first into the More menu and still work', (
        tester,
      ) async {
        await openOnPhone(tester);

        expect(find.byTooltip('Ask about this document'), findsOneWidget);
        expect(find.byTooltip('Details'), findsOneWidget);
        expect(find.byTooltip('Search in document'), findsNothing);
        expect(find.byTooltip('Notes'), findsNothing);

        await tester.tap(find.byTooltip('More actions'));
        await tester.pumpAndSettle();
        final labels = [
          for (final text in tester.widgetList<Text>(
            find.descendant(
              of: find.byType(MenuItemButton),
              matching: find.byType(Text),
            ),
          ))
            text.data,
        ];
        expect(labels.take(2), ['Search in document', 'Notes (2)']);

        await tester.tap(find.text('Notes (2)'));
        await tester.pumpAndSettle();
        expect(find.text('Paid'), findsOneWidget);
      });
    });

    testWidgets('on a wide screen every action is an icon and the menu holds '
        'only the others', (tester) async {
      final instance = FakeInstance()
        ..version = '4.8.1'
        ..documents = const [FakeDocument(42, title: 'Contract')];
      await _openDocument(tester, instance, title: 'Contract');

      for (final tooltip in [
        'Search in document',
        'Ask about this document',
        'Notes',
        'Details',
      ]) {
        expect(find.byTooltip(tooltip), findsOneWidget, reason: tooltip);
      }
      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();
      expect(find.text('Search in document'), findsNothing);
      expect(find.text('Notes'), findsNothing);
    });

    testWidgets('offer no Document Chat for a Document that is gone', (
      tester,
    ) async {
      // Deleted on the Instance after the list loaded.
      final instance = contract()
        ..failRequest = (r) =>
            r.uri.path.startsWith('/api/documents/42') ? 404 : null;
      await _openDocument(tester, instance, title: 'Contract');

      expect(find.byTooltip('Ask about this document'), findsNothing);
      expect(find.byTooltip('Notes'), findsNothing);
    });

    testWidgets('offer no Document Chat to a key without the chat '
        'permission', (tester) async {
      final instance = contract()
        ..keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'read'});
      await _openDocument(tester, instance, title: 'Contract');

      expect(find.byTooltip('Ask about this document'), findsNothing);
      expect(find.byTooltip('Details'), findsOneWidget);
      expect(find.byTooltip('More actions'), findsOneWidget);
    });
  });

  testWidgets('a PDF opens in the PDF viewer', (tester) async {
    final instance = FakeInstance()
      ..documents = const [FakeDocument(42, title: 'Contract')];

    await _openDocument(tester, instance, title: 'Contract');

    expect(find.byType(PdfViewer), findsOneWidget);
    expect(find.byKey(const ValueKey('document-image-viewer')), findsNothing);
  });

  testWidgets('the file fills the whole body edge to edge, without a '
      'framed surface', (tester) async {
    final instance = FakeInstance()
      ..documents = const [FakeDocument(42, title: 'Contract')];

    await _openDocument(tester, instance, title: 'Contract');

    expect(find.byKey(const ValueKey('document-file-surface')), findsNothing);
    final screen = tester.getSize(find.byType(Scaffold).last);
    final bar = tester.getRect(find.byType(AppBar).last);
    final file = tester.getRect(find.byType(PdfViewer));
    expect(file.width, screen.width);
    expect(file.top, bar.bottom);
    expect(file.bottom, screen.height);
  });

  testWidgets('screen readers hear PDF pages in the app language', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..documents = const [FakeDocument(42, title: 'Vertrag')];

    await _openDocument(
      tester,
      instance,
      title: 'Vertrag',
      locale: const Locale('de'),
    );

    // The viewer looks the label up here for each page it describes.
    final viewer = tester.element(find.byType(PdfViewer));
    expect(PdfrxLocalizations.of(viewer).pageLabel(2), 'Seite 2');
  });

  testWidgets('PDF pages lie flat, without a drop shadow', (tester) async {
    final instance = FakeInstance()
      ..documents = const [FakeDocument(42, title: 'Contract')];

    await _openDocument(tester, instance, title: 'Contract');

    final viewer = tester.widget<PdfViewer>(find.byType(PdfViewer));
    expect(viewer.params.pageDropShadow, isNull);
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
    await tester.tap(find.byTooltip('Weitere Aktionen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Teilen'));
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
    await _runMenuAction(tester, 'Share');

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
    await _runMenuAction(tester, 'Open in another app');

    expect(share.opened.single.mimeType, 'image/png');
    expect(share.opened.single.name, 'scan_7.png');
  });

  testWidgets('says so when no app can open the file', (tester) async {
    final share = FakeShareService()..hasAppToOpen = false;
    final instance = FakeInstance()
      ..documents = const [FakeDocument(42, title: 'Contract')];

    await _openDocument(tester, instance, title: 'Contract', share: share);
    await _runMenuAction(tester, 'Open in another app');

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
    await _openDetails(tester);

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

  group('document text in Details', () {
    testWidgets('shows a dash and no copy action when there is no text', (
      tester,
    ) async {
      final instance = FakeInstance()
        ..documents = const [FakeDocument(42, title: 'Blank scan')];

      await _openDocument(tester, instance, title: 'Blank scan');
      await _openDetails(tester);

      expectRow('Document text', '–');
      expect(find.byTooltip('Copy text'), findsNothing);
      expect(find.text('Show more'), findsNothing);
    });

    testWidgets('shows short text with a copy button and copies it', (
      tester,
    ) async {
      String? copied;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              copied = (call.arguments as Map)['text'] as String?;
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );

      final instance = FakeInstance()
        ..documents = const [
          FakeDocument(
            42,
            title: 'Receipt',
            content: 'Total amount: 42.00 EUR',
          ),
        ];

      await _openDocument(tester, instance, title: 'Receipt');
      await _openDetails(tester);

      expect(find.text('Total amount: 42.00 EUR'), findsOneWidget);
      expect(find.text('Show more'), findsNothing);
      await tester.tap(find.byTooltip('Copy text'));
      await tester.pumpAndSettle();

      expect(copied, 'Total amount: 42.00 EUR');
      expect(find.text('Document text copied.'), findsOneWidget);
    });

    testWidgets('collapses long text to a preview and expands on tap', (
      tester,
    ) async {
      final longText = List.generate(
        12,
        (i) => 'Line ${i + 1}: Extracted OCR content from the document.',
      ).join('\n');
      final instance = FakeInstance()
        ..documents = [
          FakeDocument(42, title: 'Long contract', content: longText),
        ];

      await _openDocument(tester, instance, title: 'Long contract');
      await _openDetails(tester);

      expect(find.text('Show more'), findsOneWidget);
      expect(tester.widget<Text>(find.text(longText)).maxLines, 5);

      await tester.tap(find.text('Show more'));
      await tester.pumpAndSettle();

      expect(find.text('Show less'), findsOneWidget);
      expect(tester.widget<Text>(find.text(longText)).maxLines, isNull);
    });

    testWidgets('the long text preview leaves no TextPainter undisposed', (
      tester,
    ) async {
      final longText = List.generate(
        12,
        (i) => 'Line ${i + 1}: Extracted OCR content from the document.',
      ).join('\n');
      final instance = FakeInstance()
        ..documents = [
          FakeDocument(42, title: 'Long contract', content: longText),
        ];

      await _openDocument(tester, instance, title: 'Long contract');
      await _openDetails(tester);
      await tester.tap(find.text('Show more'));
      await tester.pumpAndSettle();

      expect(find.text('Show less'), findsOneWidget);
    });
  });

  group('download action', () {
    testWidgets('saves the file and shows a confirmation snackbar', (
      tester,
    ) async {
      final share = FakeShareService();
      final instance = FakeInstance()
        ..documents = const [
          FakeDocument(42, title: 'Invoice', originalFileName: 'invoice.pdf'),
        ];

      await _openDocument(tester, instance, title: 'Invoice', share: share);
      await _runMenuAction(tester, 'Download');

      expect(share.saved, hasLength(1));
      expect(share.saved.single.name, 'invoice.pdf');
      expect(share.saved.single.mimeType, 'application/pdf');
      expect(find.text('Document saved.'), findsOneWidget);
    });

    testWidgets('shows no snackbar when the user cancels saving', (
      tester,
    ) async {
      final share = FakeShareService()..confirmSave = false;
      final instance = FakeInstance()
        ..documents = const [FakeDocument(42, title: 'Invoice')];

      await _openDocument(tester, instance, title: 'Invoice', share: share);
      await _runMenuAction(tester, 'Download');

      expect(share.saved, isEmpty);
      expect(find.text('Document saved.'), findsNothing);
      expect(find.text('Could not save the document.'), findsNothing);
    });

    testWidgets('shows an error snackbar when saving fails', (tester) async {
      final share = FakeShareService()..failure = Exception('disk full');
      final instance = FakeInstance()
        ..documents = const [FakeDocument(42, title: 'Invoice')];

      await _openDocument(tester, instance, title: 'Invoice', share: share);
      await _runMenuAction(tester, 'Download');

      expect(find.text('Could not save the document.'), findsOneWidget);
    });
  });

  group('print action', () {
    /// The overflow menu's item labelled [label].
    Finder menuItem(String label) => find.ancestor(
      of: find.text(label),
      matching: find.byType(MenuItemButton),
    );

    Future<void> openMenu(WidgetTester tester) async {
      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();
    }

    testWidgets('sits between Share and Share links, with a printer icon', (
      tester,
    ) async {
      final instance = FakeInstance()
        ..shareLinks = true
        ..documents = const [FakeDocument(42, title: 'Contract')];
      await _openDocument(tester, instance, title: 'Contract');
      await openMenu(tester);

      double top(String label) => tester.getTopLeft(menuItem(label)).dy;
      expect(top('Share'), lessThan(top('Print')));
      expect(top('Print'), lessThan(top('Share links')));
      expect(
        find.descendant(
          of: menuItem('Print'),
          matching: find.byIcon(Icons.print_outlined),
        ),
        findsOneWidget,
      );
      expect(tester.widget<MenuItemButton>(menuItem('Print')).enabled, isTrue);
    });

    testWidgets('prints the PDF as it is, named after the Document, and says '
        'nothing once done', (tester) async {
      final print = FakePrintService();
      final instance = FakeInstance()
        ..documents = const [FakeDocument(42, title: 'Contract')];
      await _openDocument(tester, instance, title: 'Contract', print: print);

      await _runMenuAction(tester, 'Print');

      final job = print.jobs.single;
      expect(job.name, 'Contract');
      expect(
        await job.layout(PdfPageFormat.a4),
        FakeInstance.fileBytes(instance.documents.single),
      );
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('says nothing when the print dialog is cancelled', (
      tester,
    ) async {
      final print = FakePrintService()..confirmPrint = false;
      final instance = FakeInstance()
        ..documents = const [FakeDocument(42, title: 'Contract')];
      await _openDocument(tester, instance, title: 'Contract', print: print);

      await _runMenuAction(tester, 'Print');

      expect(print.jobs, hasLength(1));
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('shows an error snackbar when printing fails', (tester) async {
      final print = FakePrintService()..failure = Exception('no printer');
      final instance = FakeInstance()
        ..documents = const [FakeDocument(42, title: 'Contract')];
      await _openDocument(tester, instance, title: 'Contract', print: print);

      await _runMenuAction(tester, 'Print');

      expect(find.text('Could not print the document.'), findsOneWidget);
    });

    testWidgets('reads Drucken in German, with its error snackbar', (
      tester,
    ) async {
      final print = FakePrintService()..failure = Exception('no printer');
      final instance = FakeInstance()
        ..documents = const [FakeDocument(42, title: 'Contract')];
      await _openDocument(
        tester,
        instance,
        title: 'Contract',
        print: print,
        locale: const Locale('de'),
      );

      await tester.tap(find.byTooltip('Weitere Aktionen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Drucken'));
      await tester.pumpAndSettle();

      expect(
        find.text('Das Dokument konnte nicht gedruckt werden.'),
        findsOneWidget,
      );
    });

    testWidgets('an image Document is offered for printing', (tester) async {
      final instance = FakeInstance()
        ..documents = const [
          FakeDocument(7, title: 'Receipt photo', mimeType: 'image/png'),
        ];
      await _openDocument(tester, instance, title: 'Receipt photo');
      await openMenu(tester);

      expect(tester.widget<MenuItemButton>(menuItem('Print')).enabled, isTrue);
    });

    testWidgets('is hidden for a file type that cannot be printed', (
      tester,
    ) async {
      final instance = FakeInstance()
        ..documents = const [FakeDocument(42, title: 'Notes')];
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: FakeCredentialStore(_credentials),
        overrides: [
          documentFileProvider(42).overrideWith(
            (ref) async => DocumentFile(
              bytes: Uint8List.fromList(utf8.encode('plain text')),
              mimeType: 'text/plain',
            ),
          ),
        ],
      );
      await tester.tap(find.text('Documents'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Notes'));
      await tester.pumpAndSettle();
      await openMenu(tester);

      expect(find.text('Share'), findsOneWidget);
      expect(find.text('Print'), findsNothing);
    });

    testWidgets('is disabled while the file loads', (tester) async {
      final file = Completer<DocumentFile>();
      final instance = FakeInstance()
        ..documents = const [FakeDocument(42, title: 'Contract')];
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: FakeCredentialStore(_credentials),
        overrides: [
          documentFileProvider(42).overrideWith((ref) => file.future),
        ],
      );
      await tester.tap(find.text('Documents'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Contract'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byTooltip('More actions'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(tester.widget<MenuItemButton>(menuItem('Print')).enabled, isFalse);
      expect(
        tester.widget<MenuItemButton>(menuItem('Download')).enabled,
        isFalse,
      );

      file.complete(
        DocumentFile.fromBytes(
          FakeInstance.fileBytes(instance.documents.single),
        ),
      );
      await tester.pumpAndSettle();
    });
  });

  group('delete action', () {
    testWidgets('hides Delete when the API Key lacks the delete scope', (
      tester,
    ) async {
      final instance = FakeInstance()
        ..keys[FakeInstance.validKey] = const FakeApiKey(
          scopes: {'read', 'chat', 'upload'},
        )
        ..documents = const [FakeDocument(42, title: 'Contract')];

      await _openDocument(tester, instance, title: 'Contract');
      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();

      expect(find.text('Download'), findsOneWidget);
      expect(find.text('Delete'), findsNothing);
    });

    testWidgets('hides Delete for a Document in a viewer-only Library', (
      tester,
    ) async {
      final instance = FakeInstance()
        ..documents = const [
          FakeDocument(42, title: 'Family bill', libraryId: 3),
        ];

      await _openDocument(tester, instance, title: 'Family bill');
      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();

      expect(find.text('Delete'), findsNothing);
    });

    testWidgets('cancelling the confirmation dialog keeps the Document', (
      tester,
    ) async {
      final instance = FakeInstance()
        ..documents = const [FakeDocument(42, title: 'Contract')];

      await _openDocument(tester, instance, title: 'Contract');
      await _runMenuAction(tester, 'Delete');

      expect(find.text('Delete document?'), findsOneWidget);
      expect(find.textContaining('Contract'), findsWidgets);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(
        instance.requests.where(
          (r) => r.method == 'DELETE' && r.uri.path == '/api/documents/42',
        ),
        isEmpty,
      );
      expect(find.byType(PdfViewer), findsOneWidget);
    });

    testWidgets('confirming Delete deletes the Document, clears cache and '
        'chat history, removes it from the list and closes the detail view', (
      tester,
    ) async {
      final cache = FakeAppCache();
      final history = FakeChatHistoryStore();
      final docChat = SavedChat(
        key: const DocumentChatKey(42),
        updatedAt: DateTime(2026, 10, 5),
        messages: const [ChatMessage.question('What is this?')],
      );
      history.records[docChat.key.id] = docChat.encode();
      final instance = FakeInstance()
        ..documents = const [
          FakeDocument(42, title: 'Contract'),
          FakeDocument(43, title: 'Keep me'),
        ];

      await _openDocument(
        tester,
        instance,
        title: 'Contract',
        cache: cache,
        history: history,
      );
      expect(cache.entries.keys, contains('file/42'));

      await _runMenuAction(tester, 'Delete');
      await tester.tap(find.widgetWithText(AppButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(
        instance.requests.where(
          (r) => r.method == 'DELETE' && r.uri.path == '/api/documents/42',
        ),
        hasLength(1),
      );
      expect(cache.entries.keys, isNot(contains('file/42')));
      expect(cache.entries.keys, isNot(contains('thumb/42')));
      expect(history.records.containsKey('document-42'), isFalse);
      expect(find.byType(PdfViewer), findsNothing);
      expect(find.text('Contract'), findsNothing);
      expect(find.text('Keep me'), findsOneWidget);
      expect(find.text('Document deleted.'), findsOneWidget);
    });

    testWidgets('shows an error snackbar and stays on screen when delete '
        'fails', (tester) async {
      final instance = FakeInstance()
        ..documents = const [FakeDocument(42, title: 'Contract')]
        ..failRequest = (r) =>
            r.method == 'DELETE' && r.uri.path == '/api/documents/42'
            ? 500
            : null;

      await _openDocument(tester, instance, title: 'Contract');
      await _runMenuAction(tester, 'Delete');
      await tester.tap(find.widgetWithText(AppButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(find.byType(PdfViewer), findsOneWidget);
      expect(
        find.textContaining('Could not delete the document.'),
        findsOneWidget,
      );
    });
  });

  group('in-PDF search', () {
    testWidgets(
      'shows search button for a PDF and opens/closes the search bar',
      (tester) async {
        final instance = FakeInstance()
          ..documents = const [FakeDocument(42, title: 'Contract')];

        await _openDocument(tester, instance, title: 'Contract');

        expect(find.byTooltip('Search in document'), findsOneWidget);
        expect(find.byKey(const ValueKey('pdf-search-bar')), findsNothing);

        await tester.tap(find.byTooltip('Search in document'));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('pdf-search-bar')), findsOneWidget);

        await tester.tap(find.byTooltip('Close search'));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('pdf-search-bar')), findsNothing);
      },
    );

    testWidgets('hides search button for an image document', (tester) async {
      final instance = FakeInstance()
        ..documents = const [
          FakeDocument(7, title: 'Receipt photo', mimeType: 'image/png'),
        ];

      await _openDocument(tester, instance, title: 'Receipt photo');

      expect(find.byTooltip('Search in document'), findsNothing);
    });

    testWidgets('configures PDF viewer with match highlighting callback and '
        'themed highlight colours', (tester) async {
      final instance = FakeInstance()
        ..documents = const [FakeDocument(42, title: 'Contract')];

      await _openDocument(tester, instance, title: 'Contract');

      final viewer = tester.widget<PdfViewer>(find.byType(PdfViewer));
      expect(viewer.params.pagePaintCallbacks, isNotEmpty);
      expect(viewer.params.matchTextColor, isNotNull);
      expect(viewer.params.activeMatchTextColor, isNotNull);
    });
  });
}
