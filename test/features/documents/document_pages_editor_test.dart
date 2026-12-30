import 'dart:typed_data';

import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/pinned_documents/pinned_documents_store.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/widgets/app_card.dart';
import 'package:paperless_ai/core/widgets/app_progress_bar.dart';
import 'package:paperless_ai/features/documents/data/document_pages_repository.dart';
import 'package:paperless_ai/features/documents/presentation/document_pages_editor_screen.dart';
import 'package:paperless_ai/features/documents/presentation/page_task_following.dart';
import 'package:paperless_ai/l10n/generated/app_localizations.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/fake_pinned_documents_store.dart';
import '../../support/test_app.dart';

/// Opens PDFs as [pageCount] plain pages, without the PDF engine.
PdfPagesLoader _fakeLoader(int pageCount) =>
    ({
      required bytes,
      required sourceName,
      required builder,
      required loading,
      required error,
    }) => Builder(
      builder: (context) => builder(
        context,
        pageCount,
        (context, page) => ColoredBox(
          color: Colors.white,
          child: Center(child: Text('Image $page')),
        ),
      ),
    );

/// A PDF of [pageCount] pages for [_countingLoader].
Uint8List _pdf(int pageCount) =>
    Uint8List.fromList('%PDF-1.4 pages=$pageCount'.codeUnits);

/// Opens the PDFs of [_pdf] with their number of pages, any other with 3.
Widget _countingLoader({
  required Uint8List bytes,
  required String sourceName,
  required Widget Function(BuildContext, int, PdfPageImageBuilder) builder,
  required WidgetBuilder loading,
  required WidgetBuilder error,
}) {
  final count = RegExp(r'pages=(\d+)').firstMatch(String.fromCharCodes(bytes));
  return Builder(
    builder: (context) => builder(
      context,
      int.parse(count?.group(1) ?? '3'),
      (context, page) => Text('Image $page'),
    ),
  );
}

const _checkInterval = Duration(seconds: 1);

/// Pumps frames for [duration], in small steps: a running progress bar
/// never lets `pumpAndSettle` end.
Future<void> _pumpFor(WidgetTester tester, Duration duration) async {
  const step = Duration(milliseconds: 50);
  for (var t = Duration.zero; t < duration; t += step) {
    await tester.pump(step);
  }
}

List<Override> _overrides(int pageCount) => [
  pdfPagesLoaderProvider.overrideWithValue(_fakeLoader(pageCount)),
  pageEditCheckIntervalProvider.overrideWithValue(_checkInterval),
];

Future<void> _openDocument(
  WidgetTester tester, {
  FakeInstance? instance,
  FakeNgxInstance? ngx,
  required String title,
  int pageCount = 3,
  FakePinnedDocumentsStore? pinned,
  PdfPagesLoader? loader,
  FakeCredentialStore? store,
}) async {
  await pumpTestApp(
    tester,
    locale: const Locale('en'),
    pinnedDocuments: pinned,
    instance: instance,
    httpAdapter: ngx,
    store:
        store ??
        FakeCredentialStore(
          ngx == null
              ? Credentials(
                  url: InstanceUrl.parse(FakeInstance.baseUrl),
                  apiKey: FakeInstance.validKey,
                )
              : Credentials(
                  url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
                  apiKey: FakeNgxInstance.validToken,
                  instanceType: InstanceType.paperlessNgx,
                ),
        ),
    overrides: loader == null
        ? _overrides(pageCount)
        : [pdfPagesLoaderProvider.overrideWithValue(loader)],
  );
  await tester.tap(find.text('Documents'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(title));
  await tester.pumpAndSettle();
}

Future<void> _openMenu(WidgetTester tester) async {
  await tester.tap(find.byTooltip('More actions'));
  await tester.pumpAndSettle();
}

Future<void> _openEditor(WidgetTester tester) async {
  await _openMenu(tester);
  await tester.tap(find.text('Edit pages'));
  await tester.pumpAndSettle();
}

/// The card of the page that was page [page] before editing.
Finder _tile(int page) =>
    find.ancestor(of: find.text('Page $page'), matching: find.byType(AppCard));

Future<void> _pageAction(WidgetTester tester, int page, String label) async {
  await tester.tap(
    find.descendant(of: _tile(page), matching: find.byTooltip('Page actions')),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

Future<void> _turnRight(WidgetTester tester, int page) async {
  await tester.tap(
    find.descendant(of: _tile(page), matching: find.byTooltip('Turn right')),
  );
  await tester.pumpAndSettle();
}

/// The pages in the order the grid shows them, by their number before.
List<int> _order(WidgetTester tester) {
  final labels = tester
      .widgetList<Text>(find.textContaining(RegExp(r'^Page \d+$')))
      .map((t) => int.parse(t.data!.substring(5)))
      .toList();
  return labels;
}

FakeInstance _paperlessAi({String version = '4.8.2'}) =>
    FakeInstance(version: version)
      ..documents = const [FakeDocument(1, title: 'Scan', pageCount: 3)]
      ..currentVersions = {1: 4};

FakeNgxInstance _ngx({required String version}) => FakeNgxInstance(
  version: version,
  apiVersions: version.startsWith('3.') ? {9, 10} : null,
)..documents = [FakeNgxDocument(id: 1, title: 'Scan', pageCount: 3, owner: 3)];

void main() {
  group('availability', () {
    testWidgets('Paperless-AI 4.8.2 offers Edit pages for a PDF', (
      tester,
    ) async {
      await _openDocument(tester, instance: _paperlessAi(), title: 'Scan');
      await _openMenu(tester);

      expect(find.text('Edit pages'), findsOneWidget);
    });

    testWidgets('Paperless-AI below 4.8.2 does not', (tester) async {
      await _openDocument(
        tester,
        instance: _paperlessAi(version: '4.8.1'),
        title: 'Scan',
      );
      await _openMenu(tester);

      expect(find.text('Edit pages'), findsNothing);
    });

    testWidgets('a Paperless-AI image is not offered', (tester) async {
      final instance = _paperlessAi()
        ..documents = const [
          FakeDocument(1, title: 'Photo', mimeType: 'image/png'),
        ];
      await _openDocument(tester, instance: instance, title: 'Photo');
      await _openMenu(tester);

      expect(find.text('Edit pages'), findsNothing);
    });

    testWidgets('Paperless-ngx 2.17 does not offer it', (tester) async {
      await _openDocument(
        tester,
        ngx: _ngx(version: '2.17.0'),
        title: 'Scan',
      );
      await _openMenu(tester);
      expect(find.text('Edit pages'), findsNothing);
    });

    testWidgets('a Document the user may not change is not offered', (
      tester,
    ) async {
      final ngx = _ngx(version: '2.20.0');
      ngx.documents.single.userCanChange = false;
      await _openDocument(tester, ngx: ngx, title: 'Scan');
      await _openMenu(tester);

      expect(find.text('Edit pages'), findsNothing);
    });
  });

  group('the editor', () {
    testWidgets('shows every page; Save is off until something changed', (
      tester,
    ) async {
      await _openDocument(tester, instance: _paperlessAi(), title: 'Scan');
      await _openEditor(tester);

      expect(_order(tester), [1, 2, 3]);
      expect(find.text('Image 2'), findsOneWidget);
      final save = find.widgetWithText(FilledButton, 'Save');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);

      await _turnRight(tester, 2);
      expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
      // Turned four times is as before.
      for (var i = 0; i < 3; i++) {
        await _turnRight(tester, 2);
      }
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
    });

    testWidgets('turns, removes and moves pages, saves, and undoes', (
      tester,
    ) async {
      final instance = _paperlessAi();
      await _openDocument(tester, instance: instance, title: 'Scan');
      await _openEditor(tester);

      await _turnRight(tester, 1);
      await _pageAction(tester, 2, 'Remove page');
      await _pageAction(tester, 3, 'Move earlier');
      expect(_order(tester), [3, 1]);
      await _pageAction(tester, 3, 'Turn left');

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(instance.pageEditRequests.single, {
        'pages': [
          {'page': 3, 'rotate': 270},
          {'page': 1, 'rotate': 90},
        ],
      });
      // Back on the Document.
      expect(find.byType(DocumentPagesEditorScreen), findsNothing);
      expect(find.text('Pages saved'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      expect(instance.activatedVersions, [(1, 4)]);
      expect(find.text('Pages restored'), findsOneWidget);
    });

    testWidgets('no answer to saving leaves the editor and says that the '
        'result is unknown', (tester) async {
      final instance = _paperlessAi()
        ..loseAnswer = (request) =>
            request.path.endsWith('/pages') ? FakeLostAnswer.connection : null;
      await _openDocument(tester, instance: instance, title: 'Scan');
      await _openEditor(tester);
      await _turnRight(tester, 1);
      instance.requests.clear();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(find.byType(DocumentPagesEditorScreen), findsNothing);
      expect(
        find.textContaining('The pages may still have changed'),
        findsOneWidget,
      );
      // The Document is read again.
      expect(
        instance.requests.map((r) => '${r.method} ${r.uri.path}'),
        contains('GET /api/documents/1/file'),
      );
    });

    testWidgets('no answer to Undo says that the result is unknown', (
      tester,
    ) async {
      final instance = _paperlessAi()
        ..loseAnswer = (request) =>
            request.path.endsWith('/activate') ? FakeLostAnswer.timeout : null;
      await _openDocument(tester, instance: instance, title: 'Scan');
      await _openEditor(tester);
      await _turnRight(tester, 1);
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      expect(find.text('Could not undo the change'), findsNothing);
      expect(
        find.textContaining('The pages may still have changed'),
        findsOneWidget,
      );
    });

    testWidgets('a pinned Document keeps the edited file offline', (
      tester,
    ) async {
      final instance = _paperlessAi();
      final pinned = FakePinnedDocumentsStore()
        ..entries[1] = PinnedDocument(
          documentId: 1,
          title: 'Scan',
          pinnedAt: DateTime.utc(2026, 12, 1),
        )
        ..files[1] = Uint8List.fromList('%PDF-1.4 old'.codeUnits);
      await _openDocument(
        tester,
        instance: instance,
        title: 'Scan',
        pinned: pinned,
      );
      await _openEditor(tester);
      await _turnRight(tester, 1);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(pinned.entries.keys, [1]);
      expect(
        pinned.files[1],
        FakeInstance.fileBytes(instance.documents.single),
      );
    });

    testWidgets('a pinned Document drops its offline copy when the edited '
        'file cannot be read', (tester) async {
      final instance = _paperlessAi();
      final pinned = FakePinnedDocumentsStore()
        ..entries[1] = PinnedDocument(
          documentId: 1,
          title: 'Scan',
          pinnedAt: DateTime.utc(2026, 12, 1),
        )
        ..files[1] = Uint8List.fromList('%PDF-1.4 old'.codeUnits);
      await _openDocument(
        tester,
        instance: instance,
        title: 'Scan',
        pinned: pinned,
      );
      await _openEditor(tester);
      await _turnRight(tester, 1);
      instance.failRequest = (request) =>
          request.path.endsWith('/file') ? 500 : null;

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      // Still pinned, but the old pages are not kept as its offline copy.
      expect(pinned.entries.keys, [1]);
      expect(pinned.files[1], isNull);
    });

    testWidgets('a reloaded PDF with other pages drops the split marks', (
      tester,
    ) async {
      var pageCount = 4;
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: _paperlessAi(),
        store: FakeCredentialStore(
          Credentials(
            url: InstanceUrl.parse(FakeInstance.baseUrl),
            apiKey: FakeInstance.validKey,
          ),
        ),
        overrides: [
          pdfPagesLoaderProvider.overrideWithValue(
            ({
              required bytes,
              required sourceName,
              required builder,
              required loading,
              required error,
            }) => Builder(
              builder: (context) => builder(
                context,
                pageCount,
                (context, page) => Text('Image $page'),
              ),
            ),
          ),
        ],
      );
      await tester.tap(find.text('Documents'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Scan'));
      await tester.pumpAndSettle();
      await _openEditor(tester);
      await _pageAction(tester, 4, 'Split before this page');
      expect(find.text('Document 2'), findsOneWidget);

      pageCount = 2;
      // The editor builds again with the reloaded PDF.
      tester.element(find.byType(DocumentPagesEditorScreen)).markNeedsBuild();
      await tester.pumpAndSettle();
      // And once more, now reading the reloaded pages throughout.
      tester.element(find.byType(DocumentPagesEditorScreen)).markNeedsBuild();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(_order(tester), [1, 2]);
      expect(find.text('Document 2'), findsNothing);
      // Nothing to split: Save, off until something changes.
      final save = find.widgetWithText(FilledButton, 'Save');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
    });

    testWidgets('the last page cannot be removed', (tester) async {
      await _openDocument(
        tester,
        instance: _paperlessAi(),
        title: 'Scan',
        pageCount: 2,
      );
      await _openEditor(tester);

      await _pageAction(tester, 1, 'Remove page');
      expect(_order(tester), [2]);

      await tester.tap(
        find.descendant(of: _tile(2), matching: find.byTooltip('Page actions')),
      );
      await tester.pumpAndSettle();
      final remove = find.ancestor(
        of: find.text('Remove page'),
        matching: find.byType(MenuItemButton),
      );
      expect(tester.widget<MenuItemButton>(remove).onPressed, isNull);
    });

    testWidgets('a page is dragged into a new place', (tester) async {
      await _openDocument(tester, instance: _paperlessAi(), title: 'Scan');
      await _openEditor(tester);

      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Image 1')),
      );
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
      await gesture.moveTo(tester.getCenter(find.text('Image 3').first));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(_order(tester), [2, 3, 1]);
    });

    testWidgets('screen readers move a page with custom actions', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _openDocument(tester, instance: _paperlessAi(), title: 'Scan');
      await _openEditor(tester);

      final page1 = find.semantics.byLabel('Page 1, position 1 of 3');
      final actions = tester
          .getSemantics(find.bySemanticsLabel('Page 1, position 1 of 3'))
          .getSemanticsData()
          .customSemanticsActionIds!
          .map((id) => CustomSemanticsAction.getAction(id)!.label);
      // The first page cannot move earlier.
      expect(actions, ['Move later']);

      tester.semantics.customAction(
        page1,
        const CustomSemanticsAction(label: 'Move later'),
      );
      await tester.pumpAndSettle();

      expect(_order(tester), [2, 1, 3]);
      semantics.dispose();
    });

    testWidgets('leaving with changes asks first', (tester) async {
      final instance = _paperlessAi();
      await _openDocument(tester, instance: instance, title: 'Scan');
      await _openEditor(tester);
      await _turnRight(tester, 1);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(DocumentPagesEditorScreen), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.byType(DocumentPagesEditorScreen), findsNothing);
      expect(instance.pageEditRequests, isEmpty);
    });

    testWidgets('leaving without changes asks nothing', (tester) async {
      await _openDocument(tester, instance: _paperlessAi(), title: 'Scan');
      await _openEditor(tester);

      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.text('Discard changes?'), findsNothing);
      expect(find.byType(DocumentPagesEditorScreen), findsNothing);
    });

    testWidgets('a refused PDF keeps the editor open with the reason', (
      tester,
    ) async {
      final instance = _paperlessAi()
        ..pageEditRefusal = (code: 'invalid_pdf', error: 'Encrypted');
      await _openDocument(tester, instance: instance, title: 'Scan');
      await _openEditor(tester);
      await _turnRight(tester, 1);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.byType(DocumentPagesEditorScreen), findsOneWidget);
      expect(
        find.text(
          'The PDF is encrypted or cannot be read, so its pages cannot be '
          'edited',
        ),
        findsOneWidget,
      );
    });
  });

  test('a refused edit names its reason', () {
    final l10n = lookupAppLocalizations(const Locale('en'));

    for (final (error, text) in [
      (const InvalidPdfError(), l10n.editPagesInvalidPdf),
      (const DocumentFileChangedError(), l10n.editPagesChangedMeanwhile),
      (const PagesUnchangedError(), l10n.editPagesNothingChanged),
      (const BadRequestError(statusCode: 400), l10n.errorUnexpected),
    ]) {
      expect(pageEditErrorText(l10n, error), text);
    }
  });

  test('only a refusal for not owning the Document names the owner', () {
    final l10n = lookupAppLocalizations(const Locale('en'));

    expect(
      pageEditErrorText(l10n, const DocumentOwnerOnlyError()),
      l10n.editPagesOwnerOnly,
    );
    expect(
      pageEditErrorText(l10n, const ForbiddenError()),
      l10n.errorForbidden,
    );
  });

  group('the current file', () {
    const changedMeanwhile =
        'The document changed in the meantime. Open Edit pages again.';

    testWidgets('a file changed since it was cached shows its new pages', (
      tester,
    ) async {
      final instance = _paperlessAi()..files[1] = _pdf(3);
      await _openDocument(
        tester,
        instance: instance,
        title: 'Scan',
        loader: _countingLoader,
      );
      instance
        ..files[1] = _pdf(2)
        ..currentVersions[1] = 5;

      await _openEditor(tester);
      expect(_order(tester), [1, 2]);

      await _turnRight(tester, 2);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(instance.pageEditRequests, hasLength(1));
      expect(find.byType(DocumentPagesEditorScreen), findsNothing);
    });

    testWidgets('a pinned offline copy is not edited either', (tester) async {
      final instance = _paperlessAi()..files[1] = _pdf(2);
      final pinned = FakePinnedDocumentsStore()
        ..entries[1] = PinnedDocument(
          documentId: 1,
          title: 'Scan',
          pinnedAt: DateTime.utc(2026, 12, 1),
        )
        ..files[1] = _pdf(3);
      await _openDocument(
        tester,
        instance: instance,
        title: 'Scan',
        pinned: pinned,
        loader: _countingLoader,
      );
      await _openEditor(tester);

      expect(_order(tester), [1, 2]);
    });

    testWidgets('a Document changed while editing is not saved; opened again '
        'the editor shows its new pages', (tester) async {
      final instance = _paperlessAi()..files[1] = _pdf(3);
      await _openDocument(
        tester,
        instance: instance,
        title: 'Scan',
        loader: _countingLoader,
      );
      await _openEditor(tester);
      await _pageAction(tester, 1, 'Remove page');
      instance
        ..files[1] = _pdf(2)
        ..currentVersions[1] = 5;

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(instance.pageEditRequests, isEmpty);
      expect(find.text(changedMeanwhile), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      await _openEditor(tester);
      expect(_order(tester), [1, 2]);
    });

    testWidgets('Paperless-ngx: a Document changed while editing is not '
        'split', (tester) async {
      final ngx = _ngx(version: '3.0.0');
      await _openDocument(tester, ngx: ngx, title: 'Scan');
      await _openEditor(tester);
      await _pageAction(tester, 2, 'Split before this page');
      ngx.documents.single.checksum = 'replaced';

      await tester.tap(find.widgetWithText(FilledButton, 'Split'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Split').last);
      await tester.pumpAndSettle();

      expect(ngx.pdfEdits, isEmpty);
      expect(find.text(changedMeanwhile), findsOneWidget);
    });

    testWidgets('without a connection the editor says that it cannot be '
        'opened, and opens on Try again', (tester) async {
      final instance = _paperlessAi();
      await _openDocument(tester, instance: instance, title: 'Scan');
      instance.networkFailure = FakeNetworkFailure.unreachable;
      await _openEditor(tester);

      expect(find.text('Edit pages cannot be opened'), findsOneWidget);
      expect(find.text('Image 1'), findsNothing);

      instance.networkFailure = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(_order(tester), [1, 2, 3]);
    });
  });

  group('Paperless-ngx', () {
    testWidgets('2.x warns that the original is replaced, then follows the '
        'archived PDF', (tester) async {
      final ngx = _ngx(version: '2.20.0');
      await _openDocument(tester, ngx: ngx, title: 'Scan');
      await _openEditor(tester);
      await _pageAction(tester, 2, 'Remove page');

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Replace the original?'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(ngx.pdfEdits, isEmpty);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Replace'));
      await _pumpFor(tester, const Duration(milliseconds: 900));

      expect(ngx.pdfEdits.single.operations, [
        {'page': 1},
        {'page': 3},
      ]);
      expect(find.byType(DocumentPagesEditorScreen), findsNothing);
      expect(
        find.text(
          'Being processed: the document shows the edited pages once the '
          'Instance is done',
        ),
        findsOneWidget,
      );
      expect(find.byType(AppProgressBar), findsOneWidget);

      await _pumpFor(tester, _checkInterval);
      expect(find.byType(AppProgressBar), findsOneWidget);

      ngx.makeArchive(1);
      await _pumpFor(tester, _checkInterval);
      await tester.pumpAndSettle();

      expect(find.byType(AppProgressBar), findsNothing);
      // Shown once "Being processed" is gone.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Pages saved'), findsOneWidget);
      expect(find.text('Undo'), findsNothing);
    });

    testWidgets('3.x saves a new version without asking and follows its task', (
      tester,
    ) async {
      final ngx = _ngx(version: '3.0.0');
      await _openDocument(tester, ngx: ngx, title: 'Scan');
      await _openEditor(tester);
      await _turnRight(tester, 3);

      await tester.tap(find.text('Save'));
      await _pumpFor(tester, const Duration(milliseconds: 900));
      expect(find.text('Replace the original?'), findsNothing);
      expect(ngx.pdfEdits, hasLength(1));

      ngx.finishTask('edit-1', status: 'FAILURE', result: 'Broken PDF');
      await _pumpFor(tester, _checkInterval);
      await tester.pumpAndSettle();

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      // API v10 tasks carry no result text.
      expect(
        find.text('The Instance could not edit the pages'),
        findsOneWidget,
      );
    });

    testWidgets('only the owner may edit the pages', (tester) async {
      final ngx = _ngx(version: '2.20.0');
      ngx.documents.single.owner = 99;
      await _openDocument(tester, ngx: ngx, title: 'Scan');
      await _openEditor(tester);
      await _turnRight(tester, 1);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Replace'));
      await tester.pumpAndSettle();

      expect(find.byType(DocumentPagesEditorScreen), findsOneWidget);
      expect(
        find.text('Only the owner of the document may edit its pages'),
        findsOneWidget,
      );
    });
  });

  group('splitting', () {
    Finder inSheet(Finder finder) =>
        find.descendant(of: find.byType(BottomSheet), matching: finder);

    Future<void> openSplitSheet(WidgetTester tester) async {
      await tester.tap(find.widgetWithText(FilledButton, 'Split'));
      await tester.pumpAndSettle();
    }

    testWidgets('split marks start new Documents and can be removed', (
      tester,
    ) async {
      await _openDocument(tester, instance: _paperlessAi(), title: 'Scan');
      await _openEditor(tester);

      await _pageAction(tester, 3, 'Split before this page');

      expect(find.text('Document 1'), findsOneWidget);
      expect(find.text('Document 2'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Page 3, position 3 of 3, new document 2'),
        findsOneWidget,
      );
      expect(find.widgetWithText(FilledButton, 'Split'), findsOneWidget);

      await _pageAction(tester, 3, 'Remove split');

      expect(find.text('Document 2'), findsNothing);
      final save = find.widgetWithText(FilledButton, 'Save');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
    });

    testWidgets('the first page offers no split mark', (tester) async {
      await _openDocument(tester, instance: _paperlessAi(), title: 'Scan');
      await _openEditor(tester);

      await tester.tap(
        find.descendant(of: _tile(1), matching: find.byTooltip('Page actions')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Split before this page'), findsNothing);
    });

    testWidgets('removing the only page of a part drops its mark', (
      tester,
    ) async {
      await _openDocument(tester, instance: _paperlessAi(), title: 'Scan');
      await _openEditor(tester);
      await _pageAction(tester, 3, 'Split before this page');

      await _pageAction(tester, 3, 'Remove page');

      expect(find.text('Document 2'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Save'), findsOneWidget);
    });

    testWidgets('Paperless-AI splits, trashes the original and opens the '
        'first new Document', (tester) async {
      final instance = _paperlessAi();
      await _openDocument(tester, instance: instance, title: 'Scan');
      await _openEditor(tester);
      await _pageAction(tester, 2, 'Split before this page');

      await openSplitSheet(tester);
      expect(find.text('Split into 2 documents?'), findsOneWidget);
      await tester.tap(find.text('Move the original to the trash'));
      await tester.pumpAndSettle();
      await tester.tap(inSheet(find.widgetWithText(FilledButton, 'Split')));
      await tester.pumpAndSettle();

      expect(instance.splitRequests.single, {
        'parts': [
          [1],
          [2, 3],
        ],
        'deleteOriginal': true,
      });
      // The original is gone: back on the Document list.
      expect(find.byType(DocumentPagesEditorScreen), findsNothing);
      expect(find.text('Scan (1/2)'), findsOneWidget);
      expect(find.text('Split into 2 documents'), findsOneWidget);

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Scan (1/2)'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('Open after a split opens nothing in another Account', (
      tester,
    ) async {
      final instance = _paperlessAi();
      instance.keys[fakeBobApiKey] = const FakeApiKey();
      await _openDocument(
        tester,
        instance: instance,
        title: 'Scan',
        store: twoAccountsStore(),
      );
      await _openEditor(tester);
      await _pageAction(tester, 2, 'Split before this page');
      await openSplitSheet(tester);
      await tester.tap(find.text('Move the original to the trash'));
      await tester.pumpAndSettle();
      await tester.tap(inSheet(find.widgetWithText(FilledButton, 'Split')));
      await tester.pumpAndSettle();

      await ProviderScope.containerOf(tester.element(find.text('Open')))
          .read(connectionControllerProvider.notifier)
          .switchAccount('b2');
      await _pumpFor(tester, const Duration(milliseconds: 500));
      await tester.tap(find.text('Open'));
      await _pumpFor(tester, const Duration(seconds: 1));

      expect(find.byTooltip('More actions'), findsNothing);
    });

    testWidgets('a split without an answer is not called failed and shows '
        'what the Instance holds', (tester) async {
      final instance = _paperlessAi()
        ..loseAnswer = (request) =>
            request.path.endsWith('/split') ? FakeLostAnswer.timeout : null;
      await _openDocument(tester, instance: instance, title: 'Scan');
      await _openEditor(tester);
      await _pageAction(tester, 2, 'Split before this page');
      await openSplitSheet(tester);
      await tester.tap(find.text('Move the original to the trash'));
      await tester.pumpAndSettle();
      await tester.tap(inSheet(find.widgetWithText(FilledButton, 'Split')));
      await tester.pumpAndSettle();

      expect(find.byType(DocumentPagesEditorScreen), findsNothing);
      expect(
        find.textContaining('It may still split the document'),
        findsOneWidget,
      );
      // It did split: the list shows the parts, not the original.
      expect(find.text('Scan (1/2)'), findsOneWidget);
      expect(find.text('Scan (2/2)'), findsOneWidget);
      expect(find.text('Scan'), findsNothing);
      expect(instance.splitRequests, hasLength(1));
    });

    testWidgets('no answer to turning pages before a split goes back to the '
        'original', (tester) async {
      final instance = _paperlessAi()
        ..loseAnswer = (request) =>
            request.path.endsWith('/pages') ? FakeLostAnswer.timeout : null;
      await _openDocument(tester, instance: instance, title: 'Scan');
      await _openEditor(tester);
      await _turnRight(tester, 1);
      await _pageAction(tester, 2, 'Split before this page');
      await openSplitSheet(tester);
      await tester.tap(find.text('Move the original to the trash'));
      await tester.pumpAndSettle();
      await tester.tap(inSheet(find.widgetWithText(FilledButton, 'Split')));
      await tester.pumpAndSettle();

      expect(instance.splitRequests, isEmpty);
      expect(find.byType(DocumentPagesEditorScreen), findsNothing);
      expect(
        find.textContaining('The pages may still have changed'),
        findsOneWidget,
      );
      // The Document is still open.
      expect(find.byTooltip('More actions'), findsOneWidget);
    });

    testWidgets('cancelling the sheet splits nothing', (tester) async {
      final instance = _paperlessAi();
      await _openDocument(tester, instance: instance, title: 'Scan');
      await _openEditor(tester);
      await _pageAction(tester, 2, 'Split before this page');

      await openSplitSheet(tester);
      await tester.tap(inSheet(find.text('Cancel')));
      await tester.pumpAndSettle();

      expect(instance.splitRequests, isEmpty);
      expect(find.byType(DocumentPagesEditorScreen), findsOneWidget);
    });

    testWidgets('without the delete scope the original stays', (tester) async {
      final instance = FakeInstance(
        version: '4.8.2',
        keys: {
          FakeInstance.validKey: FakeApiKey(
            scopes: FakeApiKey.allScopes.difference({'delete'}),
          ),
        },
      )..documents = const [FakeDocument(1, title: 'Scan', pageCount: 3)];
      await _openDocument(tester, instance: instance, title: 'Scan');
      await _openEditor(tester);
      await _pageAction(tester, 2, 'Split before this page');

      await openSplitSheet(tester);

      expect(find.text('Move the original to the trash'), findsNothing);
      await tester.tap(inSheet(find.widgetWithText(FilledButton, 'Split')));
      await tester.pumpAndSettle();
      expect((instance.splitRequests.single as Map)['deleteOriginal'], isFalse);
      // Back on the original.
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.text('Scan')),
        findsOneWidget,
      );
    });

    testWidgets('Paperless-ngx 3.x follows the split task', (tester) async {
      final ngx = _ngx(version: '3.0.0');
      await _openDocument(tester, ngx: ngx, title: 'Scan');
      await _openEditor(tester);
      await _pageAction(tester, 3, 'Split before this page');

      await openSplitSheet(tester);
      await tester.tap(inSheet(find.widgetWithText(FilledButton, 'Split')));
      await _pumpFor(tester, const Duration(milliseconds: 900));

      final edit = ngx.pdfEdits.single;
      expect(edit.updateDocument, isFalse);
      expect(edit.operations, [
        {'page': 1, 'doc': 0},
        {'page': 2, 'doc': 0},
        {'page': 3, 'doc': 1},
      ]);
      expect(find.byType(DocumentPagesEditorScreen), findsNothing);
      expect(
        find.text(
          'Being split: the new documents appear in the list once the '
          'Instance is done',
        ),
        findsOneWidget,
      );

      ngx.finishTask('edit-1');
      await _pumpFor(tester, _checkInterval);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      expect(find.text('Split into 2 documents'), findsOneWidget);
    });

    testWidgets('Paperless-ngx: only the owner may trash the original', (
      tester,
    ) async {
      final ngx = _ngx(version: '2.20.0');
      ngx.documents.single.owner = 99;
      await _openDocument(tester, ngx: ngx, title: 'Scan');
      await _openEditor(tester);
      await _pageAction(tester, 2, 'Split before this page');

      await openSplitSheet(tester);
      await tester.tap(find.text('Move the original to the trash'));
      await tester.pumpAndSettle();
      await tester.tap(inSheet(find.widgetWithText(FilledButton, 'Split')));
      await tester.pumpAndSettle();

      expect(find.byType(DocumentPagesEditorScreen), findsOneWidget);
      expect(
        find.text('Only the owner of the document may move it to the trash'),
        findsOneWidget,
      );
      // Nothing changed: the file is read for the Document and the editor,
      // not again.
      expect(
        ngx.requests.where((r) => r.uri.path.endsWith('/download/')),
        hasLength(2),
      );
    });

    testWidgets('Paperless-ngx 2.x: a trashed original leaves the list', (
      tester,
    ) async {
      final ngx = _ngx(version: '2.20.0');
      await _openDocument(tester, ngx: ngx, title: 'Scan');
      await _openEditor(tester);
      await _pageAction(tester, 2, 'Split before this page');

      await openSplitSheet(tester);
      await tester.tap(find.text('Move the original to the trash'));
      await tester.pumpAndSettle();
      await tester.tap(inSheet(find.widgetWithText(FilledButton, 'Split')));
      await tester.pumpAndSettle();

      // Back on a refreshed Document list.
      expect(find.byType(DocumentPagesEditorScreen), findsNothing);
      expect(find.text('Scan'), findsNothing);
      expect(find.text('Scan_1'), findsOneWidget);
      expect(find.text('Scan_2'), findsOneWidget);
    });
  });
}
