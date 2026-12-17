import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/documents/data/document_query.dart';
import 'package:paperless_ai/features/documents/presentation/active_filter_chips.dart';
import 'package:paperless_ai/features/documents/presentation/document_list_controller.dart';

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

/// Sets the Document list's query as the filters and sort would.
Future<void> _setQuery(WidgetTester tester, DocumentQuery query) async {
  ProviderScope.containerOf(tester.element(find.text('Documents').first))
      .read(documentQueryProvider.notifier)
      .update((_) => query);
  await tester.pumpAndSettle();
}

final _saveChip = find.byKey(const ValueKey('save-view-chip'));

Finder _inSheet(Finder finder) =>
    find.descendant(of: find.byType(BottomSheet).last, matching: finder);

Future<void> _enterName(WidgetTester tester, String name) async {
  await tester.enterText(_inSheet(find.byType(TextField)), name);
  await tester.pump();
}

/// Taps the sheet's main button, such as Save or Rename.
Future<void> _submit(WidgetTester tester, String label) async {
  await tester.tap(_inSheet(find.widgetWithText(FilledButton, label)));
  await tester.pumpAndSettle();
}

/// Scrolls the row of filter chips to Save as view and taps it.
Future<void> _tapSaveChip(WidgetTester tester) async {
  await tester.dragUntilVisible(
    _saveChip,
    find.byType(ActiveFilterChips),
    const Offset(-200, 0),
  );
  await tester.tap(_saveChip);
}

Future<void> _saveAs(WidgetTester tester, String name) async {
  await _tapSaveChip(tester);
  await tester.pumpAndSettle();
  await _enterName(tester, name);
  await _submit(tester, 'Save');
}

Future<void> _openSavedViews(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Saved views'));
  await tester.pumpAndSettle();
}

/// Picks [action] from the action menu of the only view that has one.
Future<void> _viewAction(WidgetTester tester, String action) async {
  await tester.tap(find.byTooltip('View actions'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(action).last);
  await tester.pumpAndSettle();
}

Iterable<RequestOptions> _sent(
  List<RequestOptions> requests,
  String method,
  String path,
) => requests.where((r) => r.method == method && r.uri.path == path);

void main() {
  group('Paperless-AI', () {
    late FakeInstance instance;

    setUp(() {
      instance = FakeInstance()
        ..documents = const [
          FakeDocument(1, title: 'Tax notice', tags: [4]),
          FakeDocument(2, title: 'Power bill', tags: [5]),
        ];
    });

    /// The parameters of the last Document page, paging left out.
    Map<String, String> lastPage() => {
      ...instance.requests
          .where(
            (r) =>
                r.uri.path == '/api/documents' &&
                r.uri.queryParameters['count'] != 'false',
          )
          .last
          .uri
          .queryParameters,
    }..remove('limit');

    testWidgets('the saved filter is what the list sends, sort included, '
        'and the new view opens with the same Documents', (tester) async {
      await _openDocuments(tester, instance: instance);
      await _setQuery(
        tester,
        const DocumentQuery(
          sort: DocumentSort(DocumentSortField.title, descending: false),
          text: 'tax',
          tags: TagFilter([4]),
        ),
      );
      final listed = lastPage();

      await _saveAs(tester, ' Taxes ');

      final body =
          _sent(instance.requests, 'POST', '/api/saved-views').single.data
              as Map;
      expect(body, {
        'name': 'Taxes',
        'filter': {'sort': 'title', 'q': 'tax', 'tags': '4'},
        'inNavigation': false,
        'libraryId': null,
      });
      expect(find.text('“Taxes” saved as a view.'), findsOneWidget);
      expect(find.text('View: Taxes'), findsOneWidget);
      expect(lastPage(), listed);
      expect(find.text('Tax notice'), findsOneWidget);
      expect(find.text('Power bill'), findsNothing);
    });

    testWidgets('a view can go in the navigation and be shared with a '
        'Library', (tester) async {
      await _openDocuments(tester, instance: instance);
      await _setQuery(tester, const DocumentQuery(text: 'bill'));

      await _tapSaveChip(tester);
      await tester.pumpAndSettle();
      await _enterName(tester, 'Bills');
      await tester.tap(_inSheet(find.text('Show in navigation')));
      await tester.tap(_inSheet(find.text('Share with')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Family').last);
      await tester.pumpAndSettle();
      await _submit(tester, 'Save');

      final body =
          _sent(instance.requests, 'POST', '/api/saved-views').single.data
              as Map;
      expect(body['inNavigation'], isTrue);
      expect(body['libraryId'], 3);
      await _openSavedViews(tester);
      expect(_inSheet(find.text('Shared')), findsOneWidget);
    });

    testWidgets('without search or filters there is nothing to save', (
      tester,
    ) async {
      await _openDocuments(tester, instance: instance);
      expect(_saveChip, findsNothing);

      await _setQuery(
        tester,
        const DocumentQuery(
          sort: DocumentSort(DocumentSortField.title, descending: false),
        ),
      );
      expect(_saveChip, findsNothing, reason: 'a sort alone filters nothing');

      await _setQuery(tester, const DocumentQuery(text: 'tax'));
      expect(_saveChip, findsOneWidget);
    });

    testWidgets('while a view is open there is nothing to save', (
      tester,
    ) async {
      instance.savedViews = const [
        FakeSavedView(id: 1, name: 'Bills', filter: {'q': 'bill'}),
      ];
      await _openDocuments(tester, instance: instance);
      await _setQuery(tester, const DocumentQuery(text: 'tax'));

      await _openSavedViews(tester);
      await tester.tap(_inSheet(find.text('Bills')));
      await tester.pumpAndSettle();

      expect(find.text('View: Bills'), findsOneWidget);
      expect(_saveChip, findsNothing);
    });

    testWidgets('a key without write may open views but not save them', (
      tester,
    ) async {
      instance
        ..keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'read'})
        ..savedViews = const [FakeSavedView(id: 1, name: 'Bills')];
      await _openDocuments(tester, instance: instance);
      await _setQuery(tester, const DocumentQuery(text: 'tax'));

      expect(_saveChip, findsNothing);
      await _openSavedViews(tester);
      expect(find.byTooltip('View actions'), findsNothing);
    });

    testWidgets('a key without a user may not save views', (tester) async {
      instance.keys[FakeInstance.validKey] = const FakeApiKey.legacy();
      await _openDocuments(tester, instance: instance);
      await _setQuery(tester, const DocumentQuery(text: 'tax'));

      expect(_saveChip, findsNothing);
    });

    testWidgets('a refused name keeps the sheet open and says why', (
      tester,
    ) async {
      instance.failRequest = (r) =>
          r.method == 'POST' && r.uri.path == '/api/saved-views' ? 400 : null;
      await _openDocuments(tester, instance: instance);
      await _setQuery(tester, const DocumentQuery(text: 'tax'));

      await _saveAs(tester, 'Taxes');

      expect(
        _inSheet(find.text('The Instance did not accept this name.')),
        findsOneWidget,
      );
      expect(find.text('View: Taxes'), findsNothing);
    });

    testWidgets('only the user\'s own views can be renamed and deleted, '
        'deleting after confirming', (tester) async {
      instance.savedViews = const [
        FakeSavedView(id: 1, name: 'Bills', filter: {'q': 'bill'}),
        FakeSavedView(id: 2, name: 'Household', libraryId: 1, owner: 'bob'),
      ];
      await _openDocuments(tester, instance: instance);
      await _openSavedViews(tester);
      expect(find.byTooltip('View actions'), findsOneWidget);

      await _viewAction(tester, 'Rename');
      await _enterName(tester, 'Invoices');
      await _submit(tester, 'Rename');

      expect(
        _sent(instance.requests, 'PATCH', '/api/saved-views/1').single.data,
        {'name': 'Invoices'},
      );
      expect(find.text('View renamed to “Invoices”.'), findsOneWidget);
      expect(_inSheet(find.text('Invoices')), findsOneWidget);

      await _viewAction(tester, 'Delete');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(_sent(instance.requests, 'DELETE', '/api/saved-views/1'), isEmpty);

      await _viewAction(tester, 'Delete');
      expect(find.text('Delete view?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(
        _sent(instance.requests, 'DELETE', '/api/saved-views/1'),
        hasLength(1),
      );
      expect(find.text('“Invoices” deleted.'), findsOneWidget);
      expect(_inSheet(find.text('Invoices')), findsNothing);
      expect(_inSheet(find.text('Household')), findsOneWidget);
    });

    testWidgets('deleting the open view leaves it', (tester) async {
      instance.savedViews = const [
        FakeSavedView(id: 1, name: 'Bills', filter: {'q': 'bill'}),
        FakeSavedView(id: 2, name: 'Taxes', filter: {'q': 'tax'}, owner: 'bob'),
      ];
      await _openDocuments(tester, instance: instance);
      await _openSavedViews(tester);
      await tester.tap(_inSheet(find.text('Bills')));
      await tester.pumpAndSettle();

      await _openSavedViews(tester);
      await _viewAction(tester, 'Delete');
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(find.text('View: Bills'), findsNothing);
    });
  });

  group('Paperless-ngx', () {
    late FakeNgxInstance ngx;

    setUp(() {
      ngx = FakeNgxInstance()
        ..documents = [
          FakeNgxDocument(id: 1, title: 'Tax notice', tags: [1]),
          FakeNgxDocument(
            id: 2,
            title: 'Power bill',
            tags: [1, 2],
            correspondent: 4,
          ),
        ];
    });

    Map<String, String> lastPage() => {
      ...ngx.requests
          .where((r) => r.uri.path == '/api/documents/')
          .last
          .uri
          .queryParameters,
    }..removeWhere((key, _) => key == 'page_size' || key == 'fields');

    void usePermissions(Set<String> Function(Set<String> all) permissions) {
      ngx.users[0] = FakeNgxUser(
        id: FakeNgxInstance.defaultUser.id,
        username: FakeNgxInstance.validUsername,
        password: FakeNgxInstance.validPassword,
        token: FakeNgxInstance.validToken,
        permissions: permissions({...allNgxDocumentPermissions}),
      );
    }

    testWidgets('the filters become rules, the sort its field, and the '
        'view opens with the same request', (tester) async {
      await _openDocuments(tester, ngx: ngx);
      await _setQuery(
        tester,
        DocumentQuery(
          sort: const DocumentSort(DocumentSortField.added, descending: false),
          text: 'bill',
          tags: const TagFilter([1, 2]),
          correspondentIds: const [4],
          created: DayRange(from: DateTime(2026), to: DateTime(2026, 12, 31)),
        ),
      );
      final listed = lastPage();

      await _tapSaveChip(tester);
      await tester.pumpAndSettle();
      expect(_inSheet(find.text('Show in navigation')), findsNothing);
      expect(_inSheet(find.text('Share with')), findsNothing);
      await _enterName(tester, 'Bills');
      await _submit(tester, 'Save');

      final body =
          _sent(ngx.requests, 'POST', '/api/saved_views/').single.data as Map;
      expect(body['name'], 'Bills');
      expect(body['sort_field'], 'added');
      expect(body['sort_reverse'], isFalse);
      expect(body['filter_rules'], [
        {'rule_type': 20, 'value': 'bill'},
        {'rule_type': 6, 'value': '1'},
        {'rule_type': 6, 'value': '2'},
        {'rule_type': 26, 'value': '4'},
        {'rule_type': 44, 'value': '2026-01-01'},
        {'rule_type': 43, 'value': '2026-12-31'},
      ]);
      expect(find.text('View: Bills'), findsOneWidget);
      expect(lastPage(), listed);
      expect(find.text('Power bill'), findsOneWidget);
      expect(find.text('Tax notice'), findsNothing);
    });

    testWidgets('without add_savedview there is nothing to save', (
      tester,
    ) async {
      usePermissions((all) => all..remove('add_savedview'));
      await _openDocuments(tester, ngx: ngx);
      await _setQuery(tester, const DocumentQuery(text: 'tax'));

      expect(_saveChip, findsNothing);
    });

    testWidgets('rename and delete follow their permissions and the '
        'view\'s own', (tester) async {
      ngx.savedViews = const [
        FakeNgxSavedView(id: 1, name: 'Bills'),
        FakeNgxSavedView(id: 2, name: 'Shared', userCanChange: false),
      ];
      usePermissions((all) => all..remove('delete_savedview'));
      await _openDocuments(tester, ngx: ngx);
      await _openSavedViews(tester);

      expect(find.byTooltip('View actions'), findsOneWidget);
      await tester.tap(find.byTooltip('View actions'));
      await tester.pumpAndSettle();
      expect(find.text('Rename'), findsOneWidget);
      expect(find.text('Delete'), findsNothing);

      await tester.tap(find.text('Rename'));
      await tester.pumpAndSettle();
      await _enterName(tester, 'Invoices');
      await _submit(tester, 'Rename');

      expect(_sent(ngx.requests, 'PATCH', '/api/saved_views/1/').single.data, {
        'name': 'Invoices',
      });
      expect(_inSheet(find.text('Invoices')), findsOneWidget);
    });

    testWidgets('a view is deleted after confirming', (tester) async {
      ngx.savedViews = const [FakeNgxSavedView(id: 1, name: 'Bills')];
      await _openDocuments(tester, ngx: ngx);
      await _openSavedViews(tester);

      await _viewAction(tester, 'Delete');
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(
        _sent(ngx.requests, 'DELETE', '/api/saved_views/1/'),
        hasLength(1),
      );
      expect(find.text('“Bills” deleted.'), findsOneWidget);
      expect(ngx.savedViews, isEmpty);
    });
  });
}
