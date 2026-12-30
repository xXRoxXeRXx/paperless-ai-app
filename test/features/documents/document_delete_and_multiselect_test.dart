import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/widgets/app_progress_bar.dart';
import 'package:paperless_ai/features/documents/presentation/document_detail_screen.dart';
import 'package:paperless_ai/features/upload/presentation/add_document_fab.dart';

import '../../support/fake_app_cache.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_share_service.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

/// Lets Dio's stream dispatch timers and dart:io file writes finish in
/// widget tests.
Future<void> _settleIo(WidgetTester tester) async {
  for (var i = 0; i < 25; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 20));
    if (find.byType(AppProgressBar).evaluate().isEmpty) break;
  }
  await tester.pumpAndSettle();
}

Future<void> _openDocuments(
  WidgetTester tester,
  FakeInstance instance, {
  FakeAppCache? cache,
  FakeShareService? share,
  Size? screenSize,
}) async {
  if (screenSize != null) {
    tester.view.physicalSize = screenSize;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }
  await pumpTestApp(
    tester,
    instance: instance,
    cache: cache,
    share: share,
    store: FakeCredentialStore(_credentials),
  );
  await tester.tap(find.text('Documents'));
  await tester.pumpAndSettle();
}

void main() {
  group('swipe to delete in the Document list', () {
    testWidgets('cancelling the confirmation dialog keeps the Document', (
      tester,
    ) async {
      final instance = FakeInstance()
        ..documents = const [
          FakeDocument(1, title: 'Contract'),
          FakeDocument(2, title: 'Receipt'),
        ];

      await _openDocuments(tester, instance);

      await tester.drag(find.text('Contract'), const Offset(-400, 0));
      await tester.pumpAndSettle();

      expect(find.text('Delete document?'), findsOneWidget);
      // The Built-in Archive keeps it in its Trash, so it is not lost.
      expect(
        find.text(
          '“Contract” moves to the trash on your Instance. You can restore '
          'it from there until it is removed for good.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('permanently'), findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('Contract'), findsOneWidget);
      expect(
        instance.requests.where(
          (r) => r.method == 'DELETE' && r.uri.path == '/api/documents/1',
        ),
        isEmpty,
      );
    });

    testWidgets('confirming swipe deletes the Document and removes it', (
      tester,
    ) async {
      final instance = FakeInstance()
        ..documents = const [
          FakeDocument(1, title: 'Contract'),
          FakeDocument(2, title: 'Receipt'),
        ];
      final cache = FakeAppCache();

      await _openDocuments(tester, instance, cache: cache);

      await tester.drag(find.text('Contract'), const Offset(-400, 0));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Contract'), findsNothing);
      expect(find.text('Receipt'), findsOneWidget);
      expect(find.text('Document deleted.'), findsOneWidget);
      expect(
        instance.requests.where(
          (r) => r.method == 'DELETE' && r.uri.path == '/api/documents/1',
        ),
        hasLength(1),
      );
      expect(cache.entries.keys, isNot(contains('thumb/1')));
    });

    testWidgets('without a Trash on the Instance, the dialog says the '
        'Document is deleted for good', (tester) async {
      final instance = FakeInstance()
        ..reportsTrash = false
        ..documents = const [FakeDocument(1, title: 'Contract')];
      await _openDocuments(tester, instance);

      await tester.drag(find.text('Contract'), const Offset(-400, 0));
      await tester.pumpAndSettle();

      expect(
        find.text(
          '“Contract” will be permanently deleted from your Instance. This '
          'cannot be undone.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('in Companion Mode the dialog names the Trash too', (
      tester,
    ) async {
      final instance = FakeInstance(archiveMode: FakeArchiveMode.paperless)
        ..documents = const [FakeDocument(1, title: 'Contract')];
      await _openDocuments(tester, instance);

      await tester.drag(find.text('Contract'), const Offset(-400, 0));
      await tester.pumpAndSettle();

      expect(find.textContaining('moves to the trash'), findsOneWidget);
    });

    testWidgets('a failed swipe delete keeps the row and reports the error', (
      tester,
    ) async {
      final instance = FakeInstance()
        ..documents = const [FakeDocument(1, title: 'Contract')]
        ..failRequest = (r) =>
            r.method == 'DELETE' && r.uri.path == '/api/documents/1'
            ? 500
            : null;

      await _openDocuments(tester, instance);

      await tester.drag(find.text('Contract'), const Offset(-400, 0));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Contract'), findsOneWidget);
      expect(
        find.textContaining('Could not delete the document.'),
        findsOneWidget,
      );
    });

    testWidgets('is disabled when the API Key lacks the delete permission', (
      tester,
    ) async {
      final instance = FakeInstance()
        ..keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'read'})
        ..documents = const [FakeDocument(1, title: 'Contract')];

      await _openDocuments(tester, instance);

      expect(find.byType(Dismissible), findsNothing);
    });

    testWidgets('is disabled for read-only Library Documents', (tester) async {
      final instance = FakeInstance()
        ..libraries = const [
          FakeLibrary(id: 1, name: 'Personal', role: 'owner'),
          FakeLibrary(id: 2, name: 'Shared', role: 'viewer'),
        ]
        ..documents = const [
          FakeDocument(1, title: 'Editable doc', libraryId: 1),
          FakeDocument(2, title: 'Readonly doc', libraryId: 2),
        ];

      await _openDocuments(tester, instance);

      expect(find.byType(Dismissible), findsOneWidget);
      expect(
        find.ancestor(
          of: find.text('Editable doc'),
          matching: find.byType(Dismissible),
        ),
        findsOneWidget,
      );
      expect(
        find.ancestor(
          of: find.text('Readonly doc'),
          matching: find.byType(Dismissible),
        ),
        findsNothing,
      );
    });
  });

  group('multiselect in the Document overview', () {
    testWidgets('long-press starts multiselect, tap toggles, last deselect '
        'exits and hides FAB while active', (tester) async {
      final instance = FakeInstance()
        ..documents = const [
          FakeDocument(1, title: 'Doc A'),
          FakeDocument(2, title: 'Doc B'),
        ];

      await _openDocuments(tester, instance);
      expect(find.byType(AddDocumentFab), findsOneWidget);

      await tester.longPress(find.text('Doc A'));
      await tester.pumpAndSettle();

      expect(find.text('1 selected'), findsOneWidget);
      expect(find.byType(AddDocumentFab), findsNothing);
      // Swipe is disabled while in multiselect mode.
      expect(find.byType(Dismissible), findsNothing);

      // Tap selects second document.
      await tester.tap(find.text('Doc B'));
      await tester.pumpAndSettle();
      expect(find.text('2 selected'), findsOneWidget);

      // Tap both again -> deselecting last exits multiselect automatically.
      await tester.tap(find.text('Doc A'));
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);

      await tester.tap(find.text('Doc B'));
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsNothing);
      expect(find.text('Documents'), findsWidgets);
      expect(find.byType(AddDocumentFab), findsOneWidget);
    });

    testWidgets('close button exits multiselect', (tester) async {
      final instance = FakeInstance()
        ..documents = const [FakeDocument(1, title: 'Doc A')];

      await _openDocuments(tester, instance);
      await tester.longPress(find.text('Doc A'));
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);

      await tester.tap(find.byTooltip('Close selection'));
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsNothing);
      expect(find.byType(AddDocumentFab), findsOneWidget);
    });

    testWidgets('select all selects only deletable Documents and clears on '
        'second tap', (tester) async {
      final instance = FakeInstance()
        ..libraries = const [
          FakeLibrary(id: 1, name: 'Personal', role: 'owner'),
          FakeLibrary(id: 2, name: 'Shared', role: 'viewer'),
        ]
        ..documents = const [
          FakeDocument(1, title: 'Doc A', libraryId: 1),
          FakeDocument(2, title: 'Doc B', libraryId: 1),
          FakeDocument(3, title: 'Readonly C', libraryId: 2),
        ];

      await _openDocuments(tester, instance);

      // Long-press an editable document to start multiselect.
      await tester.longPress(find.text('Doc A'));
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);

      // Tapping a read-only document in multiselect mode does not select it.
      await tester.tap(find.text('Readonly C'));
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);

      // Select all selects only the 2 deletable documents.
      await tester.tap(find.byTooltip('Select all'));
      await tester.pumpAndSettle();
      expect(find.text('2 selected'), findsOneWidget);

      // Second tap clears selection and exits multiselect.
      await tester.tap(find.byTooltip('Clear selection'));
      await tester.pumpAndSettle();
      expect(find.text('2 selected'), findsNothing);
      expect(find.byType(AddDocumentFab), findsOneWidget);
    });

    testWidgets('deleting multiple selected Documents removes them all', (
      tester,
    ) async {
      final instance = FakeInstance()
        ..documents = const [
          FakeDocument(1, title: 'Doc A'),
          FakeDocument(2, title: 'Doc B'),
          FakeDocument(3, title: 'Doc C'),
        ];

      await _openDocuments(tester, instance);

      await tester.longPress(find.text('Doc A'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Doc B'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Delete selected'));
      await tester.pumpAndSettle();

      expect(find.text('Delete 2 documents?'), findsOneWidget);
      expect(
        find.text(
          'These 2 documents move to the trash on your Instance. You can '
          'restore them from there until they are removed for good.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Doc A'), findsNothing);
      expect(find.text('Doc B'), findsNothing);
      expect(find.text('Doc C'), findsOneWidget);
      expect(find.text('2 documents deleted.'), findsOneWidget);
      expect(find.byType(AddDocumentFab), findsOneWidget);
    });

    testWidgets('partial failure removes succeeded Documents and keeps failed '
        'ones selected', (tester) async {
      final instance = FakeInstance()
        ..documents = const [
          FakeDocument(1, title: 'Doc A'),
          FakeDocument(2, title: 'Doc B'),
          FakeDocument(3, title: 'Doc C'),
        ]
        ..failRequest = (r) =>
            r.method == 'DELETE' && r.uri.path == '/api/documents/2'
            ? 500
            : null;

      await _openDocuments(tester, instance);

      await tester.longPress(find.text('Doc A'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Doc B'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Delete selected'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Doc A'), findsNothing);
      expect(find.text('Doc B'), findsOneWidget);
      expect(find.text('Doc C'), findsOneWidget);
      expect(find.text('1 selected'), findsOneWidget);
      expect(find.text('1 of 2 documents deleted, 1 failed.'), findsOneWidget);
    });

    testWidgets('multiselect works in Grid view without swipe', (tester) async {
      final instance = FakeInstance()
        ..documents = const [
          FakeDocument(1, title: 'Grid A'),
          FakeDocument(2, title: 'Grid B'),
        ];

      await _openDocuments(tester, instance);

      // Switch to Grid view.
      await tester.tap(find.byTooltip('Grid view'));
      await tester.pumpAndSettle();

      expect(find.byType(Dismissible), findsNothing);

      await tester.longPress(find.text('Grid A'));
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);

      await tester.tap(find.text('Grid B'));
      await tester.pumpAndSettle();
      expect(find.text('2 selected'), findsOneWidget);

      await tester.tap(find.byTooltip('Delete selected'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Grid A'), findsNothing);
      expect(find.text('Grid B'), findsNothing);
      expect(find.text('2 documents deleted.'), findsOneWidget);
    });

    testWidgets('is completely disabled without delete permission', (
      tester,
    ) async {
      final instance = FakeInstance()
        ..keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'read'})
        ..documents = const [FakeDocument(1, title: 'Doc A')];

      await _openDocuments(tester, instance);

      await tester.longPress(find.text('Doc A'));
      await tester.pumpAndSettle();

      expect(find.text('1 selected'), findsNothing);
      expect(find.byTooltip('Delete selected'), findsNothing);
    });

    testWidgets('on a wide screen, deleting the open Document closes the '
        'detail pane', (tester) async {
      final instance = FakeInstance()
        ..documents = const [
          FakeDocument(1, title: 'Open Doc'),
          FakeDocument(2, title: 'Other Doc'),
        ];

      await _openDocuments(tester, instance, screenSize: const Size(1000, 800));

      // Open Doc 1 in the detail pane.
      await tester.tap(find.text('Open Doc'));
      await tester.pumpAndSettle();
      expect(find.byType(DocumentDetailScreen), findsOneWidget);

      // Delete Doc 1 via multiselect.
      await tester.longPress(find.text('Open Doc').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Delete selected'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.byType(DocumentDetailScreen), findsNothing);
      expect(find.text('No document open'), findsOneWidget);
    });
  });

  group('multiselect ZIP download in the Document overview', () {
    testWidgets('hides Download selected on Paperless-AI older than 4.8.1', (
      tester,
    ) async {
      final instance = FakeInstance(version: '4.8.0')
        ..documents = const [FakeDocument(1, title: 'Doc A')];

      await _openDocuments(tester, instance);
      await tester.longPress(find.text('Doc A'));
      await tester.pumpAndSettle();

      expect(find.text('1 selected'), findsOneWidget);
      expect(find.byTooltip('Download selected'), findsNothing);
      expect(find.byTooltip('Delete selected'), findsOneWidget);
    });

    testWidgets(
      'read-only key on 4.8.1+ can select Documents and download original files as ZIP',
      (tester) async {
        final share = FakeShareService();
        final instance = FakeInstance(version: '4.8.1')
          ..keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'read'})
          ..documents = const [
            FakeDocument(10, title: 'Tax 2025'),
            FakeDocument(20, title: 'Invoice 2025'),
          ];

        await _openDocuments(tester, instance, share: share);

        await tester.longPress(find.text('Tax 2025'));
        await tester.pumpAndSettle();
        expect(find.text('1 selected'), findsOneWidget);
        expect(find.byTooltip('Delete selected'), findsNothing);
        expect(find.byTooltip('Download selected'), findsOneWidget);

        await tester.tap(find.text('Invoice 2025'));
        await tester.pumpAndSettle();
        expect(find.text('2 selected'), findsOneWidget);

        await tester.tap(find.byTooltip('Download selected'));
        await _settleIo(tester);

        expect(share.saved, hasLength(1));
        expect(share.saved.single.name, instance.zipDownloadFileName);
        expect(share.saved.single.mimeType, 'application/zip');
        expect(share.saved.single.bytes, instance.zipDownloadBytes);

        final downloadReq = instance.requests.singleWhere(
          (r) => r.uri.path == '/api/documents/download',
        );
        expect(downloadReq.method, 'GET');
        expect(downloadReq.uri.queryParameters['original'], 'true');
        expect(downloadReq.uri.queryParameters['ids']!.split(',').toSet(), {
          '10',
          '20',
        });

        expect(find.text('Archive saved.'), findsOneWidget);
        expect(find.text('2 selected'), findsNothing);
      },
    );

    testWidgets(
      'on 4.8.1+ with mixed Libraries, read-only Documents are selectable for '
      'ZIP download while Delete stays disabled when a read-only Document is picked',
      (tester) async {
        final instance = FakeInstance(version: '4.8.1')
          ..libraries = const [
            FakeLibrary(id: 1, name: 'Personal', role: 'owner'),
            FakeLibrary(id: 2, name: 'Shared', role: 'viewer'),
          ]
          ..documents = const [
            FakeDocument(1, title: 'Doc A', libraryId: 1),
            FakeDocument(2, title: 'Readonly B', libraryId: 2),
          ];

        await _openDocuments(tester, instance);

        await tester.longPress(find.text('Doc A'));
        await tester.pumpAndSettle();
        expect(find.text('1 selected'), findsOneWidget);

        // Selecting a read-only Document succeeds on 4.8.1+.
        await tester.tap(find.text('Readonly B'));
        await tester.pumpAndSettle();
        expect(find.text('2 selected'), findsOneWidget);

        // Delete is disabled because Readonly B cannot be deleted.
        final deleteButton = tester.widget<IconButton>(
          find.ancestor(
            of: find.byIcon(Icons.delete_outline),
            matching: find.byType(IconButton),
          ),
        );
        expect(deleteButton.onPressed, isNull);
      },
    );

    testWidgets('cancelling an in-progress ZIP download keeps selection and '
        'saves nothing', (tester) async {
      final share = FakeShareService();
      final stream = StreamController<Uint8List>();
      final instance = FakeInstance(version: '4.8.1')
        ..zipDownloadStream = stream
        ..documents = const [FakeDocument(1, title: 'Large Doc')];

      await _openDocuments(tester, instance, share: share);
      await tester.longPress(find.text('Large Doc'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Download selected'));
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      stream.add(Uint8List.fromList([1, 2, 3]));
      await tester.pump(const Duration(milliseconds: 20));

      expect(find.text('Downloading ZIP…'), findsOneWidget);
      expect(find.byType(AppProgressBar), findsOneWidget);

      await tester.tap(find.byTooltip('Cancel download'));
      await _settleIo(tester);

      expect(instance.zipDownloadCancellations, 1);
      expect(share.saved, isEmpty);
      expect(find.text('1 selected'), findsOneWidget);
      expect(find.text('Archive saved.'), findsNothing);
    });

    testWidgets(
      'failed ZIP download keeps selection and shows error snackbar',
      (tester) async {
        final share = FakeShareService();
        final instance = FakeInstance(version: '4.8.1')
          ..documents = const [FakeDocument(1, title: 'Doc A')]
          ..failRequest = (r) =>
              r.uri.path == '/api/documents/download' ? 500 : null;

        await _openDocuments(tester, instance, share: share);
        await tester.longPress(find.text('Doc A'));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Download selected'));
        await _settleIo(tester);

        expect(share.saved, isEmpty);
        expect(find.text('1 selected'), findsOneWidget);
        expect(
          find.textContaining('Could not download the selected documents:'),
          findsOneWidget,
        );
      },
    );

    testWidgets('cancelling Save-as dialog keeps selection with no snackbar', (
      tester,
    ) async {
      final share = FakeShareService()..confirmSave = false;
      final instance = FakeInstance(version: '4.8.1')
        ..documents = const [FakeDocument(1, title: 'Doc A')];

      await _openDocuments(tester, instance, share: share);
      await tester.longPress(find.text('Doc A'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Download selected'));
      await _settleIo(tester);

      expect(share.saved, isEmpty);
      expect(find.text('1 selected'), findsOneWidget);
      expect(find.text('Archive saved.'), findsNothing);
    });
  });
}
