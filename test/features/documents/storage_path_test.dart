import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/widgets/app_button_group.dart';
import 'package:paperless_ai/core/widgets/app_filter_sheet.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/test_app.dart';

final _aiCredentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

final _ngxCredentials = Credentials(
  url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
  apiKey: FakeNgxInstance.validToken,
  instanceType: InstanceType.paperlessNgx,
);

/// A Built-in Archive on 4.11.0 with two writable Libraries: storage path
/// 4 in Library 1, 6 in Library 2.
FakeInstance _builtIn() => FakeInstance()
  ..version = '4.11.0'
  ..libraries = const [
    FakeLibrary(id: 1, name: 'Home', role: 'editor'),
    FakeLibrary(id: 2, name: 'Office', role: 'editor'),
  ]
  ..storagePaths = const [
    FakeMetadataItem(4, 'Taxes', libraryId: 1),
    FakeMetadataItem(5, 'Insurance', libraryId: 1),
    FakeMetadataItem(6, 'Contracts', libraryId: 2),
  ]
  ..documents = const [
    FakeDocument(1, title: 'Tax notice', storagePath: 4),
    FakeDocument(2, title: 'Power bill'),
    FakeDocument(3, title: 'Lease', libraryId: 2),
  ];

FakeNgxInstance _ngx() => FakeNgxInstance()
  ..storagePaths = const [
    FakeNgxItem(id: 4, name: 'Taxes'),
    FakeNgxItem(id: 6, name: 'Contracts'),
  ]
  ..documents = [
    FakeNgxDocument(id: 1, title: 'Tax notice', storagePath: 4),
    FakeNgxDocument(id: 2, title: 'Power bill'),
    FakeNgxDocument(id: 3, title: 'Lease', storagePath: 6),
  ];

/// Opens the Document list on a tall surface.
Future<void> _openDocuments(
  WidgetTester tester, {
  FakeInstance? instance,
  FakeNgxInstance? ngx,
}) async {
  tester.view.physicalSize = Size(
    tester.view.physicalSize.width,
    tester.view.physicalSize.height * 4,
  );
  addTearDown(tester.view.resetPhysicalSize);
  await pumpTestApp(
    tester,
    locale: const Locale('en'),
    instance: instance,
    httpAdapter: ngx,
    store: FakeCredentialStore(ngx == null ? _aiCredentials : _ngxCredentials),
  );
  await tester.tap(find.text('Documents'));
  await tester.pumpAndSettle();
}

Future<void> _openDetails(WidgetTester tester, String title) async {
  await tester.tap(find.text(title));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Details'));
  await tester.pumpAndSettle();
}

Future<void> _openEditSheet(WidgetTester tester, String title) async {
  await tester.tap(find.text(title));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('More actions'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Edit details'));
  await tester.pumpAndSettle();
}

/// Picks [option] in the storage path picker of the open edit sheet.
Future<void> _pickStoragePath(WidgetTester tester, String option) async {
  await tester.tap(find.text('Storage path'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.tap(find.text('Done'));
  await tester.pumpAndSettle();
}

Future<void> _select(WidgetTester tester, List<String> titles) async {
  await tester.longPress(find.text(titles.first));
  await tester.pumpAndSettle();
  for (final title in titles.skip(1)) {
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byTooltip('Edit selected'));
  await tester.pumpAndSettle();
}

Future<void> _openStoragePathFilter(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Filters'));
  await tester.pumpAndSettle();
  // The button group scrolls sideways where its labels do not fit.
  final button = find.descendant(
    of: find.byType(AppButtonGroup<FilterCategory>),
    matching: find.text('Storage path'),
  );
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

Finder _inSheet(String text) =>
    find.descendant(of: find.byType(BottomSheet), matching: find.text(text));

void main() {
  group('Built-in Archive', () {
    testWidgets('the details show the storage path by name', (tester) async {
      await _openDocuments(tester, instance: _builtIn());
      await _openDetails(tester, 'Tax notice');

      expect(find.text('Storage path'), findsOneWidget);
      expect(find.text('Taxes'), findsOneWidget);
      expect(find.textContaining('{{'), findsNothing);
    });

    testWidgets('a Document without one shows a dash', (tester) async {
      await _openDocuments(tester, instance: _builtIn());
      await _openDetails(tester, 'Power bill');

      expect(
        find.descendant(
          of: find.ancestor(
            of: find.text('Storage path'),
            matching: find.byType(ListTile),
          ),
          matching: find.text('–'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('without storage paths they are hidden everywhere', (
      tester,
    ) async {
      final instance = _builtIn()..storagePaths = const [];
      await _openDocuments(tester, instance: instance);
      await tester.tap(find.byTooltip('Filters'));
      await tester.pumpAndSettle();
      expect(_inSheet('Storage path'), findsNothing);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      await _openDetails(tester, 'Tax notice');
      expect(find.text('Storage path'), findsNothing);
    });

    testWidgets('Companion Mode hides them', (tester) async {
      final instance = _builtIn()..archiveMode = FakeArchiveMode.paperless;
      await _openDocuments(tester, instance: instance);
      await _openDetails(tester, 'Tax notice');

      expect(find.text('Storage path'), findsNothing);
    });

    testWidgets('the edit sheet offers the Library\'s storage paths and '
        'sends the id', (tester) async {
      final instance = _builtIn();
      await _openDocuments(tester, instance: instance);
      await _openEditSheet(tester, 'Power bill');

      await tester.tap(find.text('Storage path'));
      await tester.pumpAndSettle();
      expect(find.text('Insurance'), findsOneWidget);
      expect(find.text('Contracts'), findsNothing);
      await tester.tap(find.text('Insurance'));
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(instance.documentEditRequests.single, {'storagePath': 5});
    });

    testWidgets('None clears the storage path', (tester) async {
      final instance = _builtIn();
      await _openDocuments(tester, instance: instance);
      await _openEditSheet(tester, 'Tax notice');

      await _pickStoragePath(tester, 'None');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(instance.documentEditRequests.single, {'storagePath': null});
    });

    testWidgets('a bulk edit sets the storage path', (tester) async {
      final instance = _builtIn();
      await _openDocuments(tester, instance: instance);
      await _select(tester, ['Tax notice', 'Power bill']);

      await tester.tap(find.text('Set storage path'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Insurance'));
      await tester.pump();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      expect(instance.bulkEditRequests.single, {'storagePath': 5});
      expect(find.text('2 documents changed.'), findsOneWidget);
    });

    testWidgets('a bulk edit cannot set it before 4.11.0', (tester) async {
      final instance = _builtIn()..version = '4.10.0';
      await _openDocuments(tester, instance: instance);
      await _select(tester, ['Tax notice']);

      expect(find.text('Set document type'), findsOneWidget);
      expect(find.text('Set storage path'), findsNothing);
    });

    testWidgets('a selection across Libraries cannot set it', (tester) async {
      await _openDocuments(tester, instance: _builtIn());
      await _select(tester, ['Tax notice', 'Lease']);

      expect(find.text('Set document type'), findsOneWidget);
      expect(find.text('Set storage path'), findsNothing);
    });

    testWidgets('the filter takes one storage path', (tester) async {
      final instance = _builtIn()
        ..documents = const [
          FakeDocument(1, title: 'Tax notice', storagePath: 4),
          FakeDocument(2, title: 'Health card', storagePath: 5),
          FakeDocument(3, title: 'Power bill'),
        ];
      await _openDocuments(tester, instance: instance);
      await _openStoragePathFilter(tester);

      await tester.tap(_inSheet('Taxes'));
      await tester.pumpAndSettle();
      await tester.tap(_inSheet('Insurance'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(find.text('Storage path: Insurance'), findsOneWidget);
      expect(find.text('Storage path: Taxes'), findsNothing);
      expect(find.text('Health card'), findsOneWidget);
      expect(find.text('Tax notice'), findsNothing);
      expect(
        instance.requests
            .lastWhere((r) => r.uri.path == '/api/documents')
            .uri
            .queryParameters['storagePath'],
        '5',
      );
    });
  });

  group('Paperless-ngx', () {
    testWidgets('the details show the storage path', (tester) async {
      await _openDocuments(tester, ngx: _ngx());
      await _openDetails(tester, 'Tax notice');

      expect(find.text('Storage path'), findsOneWidget);
      expect(find.text('Taxes'), findsOneWidget);
    });

    testWidgets('an edit sends the id', (tester) async {
      final ngx = _ngx();
      await _openDocuments(tester, ngx: ngx);
      await _openEditSheet(tester, 'Tax notice');
      await _pickStoragePath(tester, 'Contracts');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final patch = ngx.requests.lastWhere((r) => r.method == 'PATCH').data;
      expect(patch, {'storage_path': 6});
      expect(ngx.documents.first.storagePath, 6);
    });

    testWidgets('a bulk edit sets it with set_storage_path', (tester) async {
      final ngx = _ngx();
      await _openDocuments(tester, ngx: ngx);
      await _select(tester, ['Tax notice', 'Power bill']);

      await tester.tap(find.text('Set storage path'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Contracts'));
      await tester.pump();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      expect(ngx.bulkEdits.single['method'], 'set_storage_path');
      expect(ngx.bulkEdits.single['parameters'], {'storage_path': 6});
    });

    testWidgets('the filter takes several storage paths', (tester) async {
      final ngx = _ngx();
      await _openDocuments(tester, ngx: ngx);
      await _openStoragePathFilter(tester);

      await tester.tap(_inSheet('Taxes'));
      await tester.pumpAndSettle();
      await tester.tap(_inSheet('Contracts'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(find.text('Storage path: Taxes'), findsOneWidget);
      expect(find.text('Storage path: Contracts'), findsOneWidget);
      expect(find.text('Tax notice'), findsOneWidget);
      expect(find.text('Lease'), findsOneWidget);
      expect(find.text('Power bill'), findsNothing);
    });
  });
}
