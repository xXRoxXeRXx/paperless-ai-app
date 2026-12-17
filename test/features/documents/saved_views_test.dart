import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/account.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/documents/presentation/saved_views_controller.dart';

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

const _documents = [
  FakeDocument(1, title: 'Tax notice', tags: [4]),
  FakeDocument(2, title: 'Power bill', tags: [5]),
  FakeDocument(3, title: 'Lease'),
];

/// Opens the Document list on a tall surface.
Future<void> _openDocuments(
  WidgetTester tester, {
  FakeInstance? instance,
  FakeNgxInstance? ngx,
  FakeCredentialStore? store,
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
    store:
        store ??
        FakeCredentialStore(ngx == null ? _aiCredentials : _ngxCredentials),
  );
  await tester.tap(find.text('Documents'));
  await tester.pumpAndSettle();
}

Future<void> _openSheet(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Saved views'));
  await tester.pumpAndSettle();
}

Future<void> _openView(WidgetTester tester, String name) async {
  await _openSheet(tester);
  await tester.tap(_inSheet(name));
  await tester.pumpAndSettle();
}

Future<void> _search(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.testTextInput.receiveAction(TextInputAction.search);
  await tester.pumpAndSettle();
}

Finder _inSheet(String text) =>
    find.descendant(of: find.byType(BottomSheet), matching: find.text(text));

/// The titles of the rows in the Saved Views sheet, top to bottom.
List<String> _sheetRows(WidgetTester tester) => [
  for (final tile in tester.widgetList<ListTile>(
    find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(ListTile),
    ),
  ))
    ((tile.title! as Text).data ?? ''),
];

ListTile _row(WidgetTester tester, String name) => tester.widget<ListTile>(
  find.ancestor(of: _inSheet(name), matching: find.byType(ListTile)),
);

bool _isPage(RequestOptions request) =>
    request.uri.path == '/api/documents' &&
    request.uri.queryParameters['count'] != 'false';

/// The parameters of the last Document page, paging left out.
Map<String, String> _lastPage(FakeInstance instance) =>
    {...instance.requests.where(_isPage).last.uri.queryParameters}
      ..remove('limit');

bool _iconButtonEnabled(WidgetTester tester, String tooltip) =>
    tester
        .widget<IconButton>(
          find.ancestor(
            of: find.byTooltip(tooltip),
            matching: find.byType(IconButton),
          ),
        )
        .onPressed !=
    null;

void main() {
  group('Paperless-AI', () {
    late FakeInstance instance;

    setUp(() {
      instance = FakeInstance()..documents = _documents;
    });

    testWidgets('a view is sent with its filter and sort as stored, even '
        'those the app has no controls for', (tester) async {
      const filter = {
        'tagsNone': '4',
        'cf': '[{"field":2,"op":"exists"}]',
        'modifiedFrom': '2026-01-01',
        'sort': '-modified',
      };
      instance.savedViews = const [
        FakeSavedView(id: 1, name: 'Without taxes', filter: filter),
      ];
      await _openDocuments(tester, instance: instance);

      await _openView(tester, 'Without taxes');

      expect(_lastPage(instance), filter);
      expect(find.text('View: Without taxes'), findsOneWidget);
      expect(find.text('Tax notice'), findsNothing);
      expect(find.text('Power bill'), findsOneWidget);
    });

    testWidgets('pinned views come first and shared ones say so', (
      tester,
    ) async {
      instance.savedViews = const [
        FakeSavedView(id: 1, name: 'Bills'),
        FakeSavedView(id: 2, name: 'Household', libraryId: 1, owner: 'bob'),
        FakeSavedView(id: 3, name: 'Inbox', inNavigation: true),
        FakeSavedView(id: 4, name: 'Not mine', owner: 'bob'),
      ];
      await _openDocuments(tester, instance: instance);

      await _openSheet(tester);

      expect(_sheetRows(tester), ['Inbox', 'Bills', 'Household']);
      expect(
        find.descendant(
          of: find.ancestor(
            of: _inSheet('Household'),
            matching: find.byType(ListTile),
          ),
          matching: find.text('Shared'),
        ),
        findsOneWidget,
      );
      expect(_inSheet('Shared'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is Icon && w.semanticLabel == 'In navigation',
        ),
        findsOneWidget,
      );
    });

    testWidgets('without Saved Views there is no button', (tester) async {
      await _openDocuments(tester, instance: instance);

      expect(
        instance.requests.where((r) => r.uri.path == '/api/saved-views'),
        hasLength(1),
      );
      expect(find.byTooltip('Saved views'), findsNothing);
    });

    testWidgets('a key without a user neither asks nor offers them', (
      tester,
    ) async {
      instance
        ..keys[FakeInstance.validKey] = const FakeApiKey.legacy()
        ..savedViews = const [FakeSavedView(id: 1, name: 'Bills')];
      await _openDocuments(tester, instance: instance);

      expect(
        instance.requests.where((r) => r.uri.path == '/api/saved-views'),
        isEmpty,
      );
      expect(find.byTooltip('Saved views'), findsNothing);
    });

    testWidgets('views that fail to load leave no button', (tester) async {
      instance
        ..savedViews = const [FakeSavedView(id: 1, name: 'Bills')]
        ..failRequest = (r) => r.uri.path == '/api/saved-views' ? 500 : null;
      await _openDocuments(tester, instance: instance);

      expect(find.byTooltip('Saved views'), findsNothing);
      expect(find.text('Tax notice'), findsOneWidget);
    });

    testWidgets('while a view is open, filters, sort and Library are '
        'disabled; leaving it returns to the earlier search', (tester) async {
      instance.savedViews = const [
        FakeSavedView(id: 1, name: 'Leases', filter: {'q': 'lease'}),
      ];
      await _openDocuments(tester, instance: instance);
      await _search(tester, 'bill');
      final before = _lastPage(instance);

      await _openView(tester, 'Leases');

      expect(_iconButtonEnabled(tester, 'Filters'), isFalse);
      expect(_iconButtonEnabled(tester, 'Sort'), isFalse);
      expect(
        tester
            .widget<FilterChip>(
              find.ancestor(
                of: find.text('All libraries'),
                matching: find.byType(FilterChip),
              ),
            )
            .onSelected,
        isNull,
      );
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      expect(find.text('Lease'), findsOneWidget);

      await tester.tap(find.byTooltip('Leave view'));
      await tester.pumpAndSettle();

      expect(find.text('View: Leases'), findsNothing);
      expect(_lastPage(instance), before);
      expect(find.text('Power bill'), findsOneWidget);
      expect(find.text('Lease'), findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'bill',
      );
      expect(_iconButtonEnabled(tester, 'Filters'), isTrue);
      expect(_iconButtonEnabled(tester, 'Sort'), isTrue);
    });

    testWidgets('searching leaves the view', (tester) async {
      instance.savedViews = const [
        FakeSavedView(id: 1, name: 'Leases', filter: {'q': 'lease'}),
      ];
      await _openDocuments(tester, instance: instance);
      await _openView(tester, 'Leases');

      await _search(tester, 'tax');

      expect(find.text('View: Leases'), findsNothing);
      expect(_lastPage(instance)['q'], 'tax');
      expect(find.text('Tax notice'), findsOneWidget);
    });

    testWidgets('the open view is selected in the sheet', (tester) async {
      instance.savedViews = const [
        FakeSavedView(id: 1, name: 'Bills'),
        FakeSavedView(id: 2, name: 'Leases'),
      ];
      await _openDocuments(tester, instance: instance);
      await _openView(tester, 'Leases');

      await _openSheet(tester);

      expect(_row(tester, 'Leases').selected, isTrue);
      expect(_row(tester, 'Bills').selected, isFalse);
    });

    testWidgets('pull to refresh reads the views again', (tester) async {
      await _openDocuments(tester, instance: instance);
      expect(find.byTooltip('Saved views'), findsNothing);
      instance.savedViews = const [FakeSavedView(id: 1, name: 'Bills')];

      // The surface is four times as tall: so is the pull it takes.
      await tester.fling(find.text('Tax notice'), const Offset(0, 1600), 1000);
      await tester.pumpAndSettle();

      expect(find.byTooltip('Saved views'), findsOneWidget);
    });

    testWidgets('an Account switch leaves the view and its list', (
      tester,
    ) async {
      const bobKey = 'pai_bbbb2222_S3cretS3cretS3cretS3cret';
      instance
        ..keys[bobKey] = const FakeApiKey(username: 'bob')
        ..savedViews = const [
          FakeSavedView(id: 1, name: 'Leases', filter: {'q': 'lease'}),
        ];
      final store = FakeCredentialStore()
        ..accounts = AccountList(
          accounts: [
            Account(id: 'a1', credentials: _aiCredentials),
            Account(
              id: 'b2',
              credentials: Credentials(url: _aiCredentials.url, apiKey: bobKey),
            ),
          ],
          activeId: 'a1',
        );
      await _openDocuments(tester, instance: instance, store: store);
      await _openView(tester, 'Leases');
      expect(find.text('View: Leases'), findsOneWidget);

      final container = ProviderScope.containerOf(
        tester.element(find.text('View: Leases')),
      );
      await container
          .read(connectionControllerProvider.notifier)
          .switchAccount('b2');
      await tester.pumpAndSettle();

      expect(find.text('View: Leases'), findsNothing);
      expect(find.byTooltip('Saved views'), findsNothing);
      expect(find.text('Tax notice'), findsOneWidget);
    });

    testWidgets('a view without matches says so, not that the archive is '
        'empty', (tester) async {
      instance.savedViews = const [
        FakeSavedView(id: 1, name: 'Nothing', filter: {'q': 'nowhere'}),
      ];
      await _openDocuments(tester, instance: instance);

      await _openView(tester, 'Nothing');

      expect(find.text('No matching documents'), findsOneWidget);
      expect(find.text('No documents yet'), findsNothing);
    });

    testWidgets('pull to refresh follows a renamed view and leaves a '
        'deleted one', (tester) async {
      instance.savedViews = const [
        FakeSavedView(id: 1, name: 'Leases', filter: {'q': 'lease'}),
      ];
      await _openDocuments(tester, instance: instance);
      await _openView(tester, 'Leases');

      instance.savedViews = const [
        FakeSavedView(id: 1, name: 'Rentals', filter: {'q': 'lease'}),
      ];
      await tester.fling(find.text('Lease'), const Offset(0, 1600), 1000);
      await tester.pumpAndSettle();

      expect(find.text('View: Rentals'), findsOneWidget);

      instance.savedViews = const [];
      await tester.fling(find.text('Lease'), const Offset(0, 1600), 1000);
      await tester.pumpAndSettle();

      expect(find.text('View: Rentals'), findsNothing);
      expect(find.text('Tax notice'), findsOneWidget);
    });

    testWidgets('signing out closes the view', (tester) async {
      instance.savedViews = const [
        FakeSavedView(id: 1, name: 'Leases', filter: {'q': 'lease'}),
      ];
      await _openDocuments(tester, instance: instance);
      await _openView(tester, 'Leases');
      final container = ProviderScope.containerOf(
        tester.element(find.text('View: Leases')),
      );

      // Signing out clears files: that needs the real clock.
      await tester.runAsync(
        () =>
            container.read(connectionControllerProvider.notifier).disconnect(),
      );
      await tester.pumpAndSettle();

      expect(container.read(openSavedViewProvider), isNull);
      expect(find.text('View: Leases'), findsNothing);
    });
  });

  group('Paperless-ngx', () {
    late FakeNgxInstance ngx;

    setUp(() {
      ngx = FakeNgxInstance()
        ..documents = [
          FakeNgxDocument(id: 1, title: 'Tax notice', tags: [1]),
          FakeNgxDocument(id: 2, title: 'Power bill', tags: [1, 2]),
          FakeNgxDocument(
            id: 3,
            title: 'Water bill',
            tags: [1],
            correspondent: 4,
          ),
          FakeNgxDocument(id: 4, title: 'Lease'),
        ];
    });

    Map<String, String> lastPage() => {
      ...ngx.requests
          .where((r) => r.uri.path == '/api/documents/')
          .last
          .uri
          .queryParameters,
    }..removeWhere((key, _) => key == 'page_size' || key == 'fields');

    testWidgets('a view\'s rules and sort become the list parameters', (
      tester,
    ) async {
      ngx.savedViews = const [
        FakeNgxSavedView(
          id: 1,
          name: 'Bills',
          rules: [(6, '1'), (17, '2'), (27, '4'), (0, 'bill')],
          sortField: 'title',
          sortReverse: false,
        ),
      ];
      await _openDocuments(tester, ngx: ngx);

      await _openView(tester, 'Bills');

      expect(lastPage(), {
        'ordering': 'title',
        'tags__id__all': '1',
        'tags__id__none': '2',
        'correspondent__id__none': '4',
        'title__icontains': 'bill',
      });
      expect(find.text('View: Bills'), findsOneWidget);
      expect(find.text('Power bill'), findsNothing);
      expect(find.text('Water bill'), findsNothing);
      expect(find.text('Tax notice'), findsNothing);
    });

    testWidgets('a view with a rule the app cannot apply is listed '
        'disabled and never opened', (tester) async {
      ngx.savedViews = const [
        FakeNgxSavedView(id: 1, name: 'By owner', rules: [(6, '1'), (32, '3')]),
      ];
      await _openDocuments(tester, ngx: ngx);
      final pages = ngx.requests
          .where((r) => r.uri.path == '/api/documents/')
          .length;

      await _openSheet(tester);
      expect(_row(tester, 'By owner').enabled, isFalse);
      expect(_inSheet('Uses filters the app cannot apply yet'), findsOneWidget);
      await tester.tap(_inSheet('By owner'));
      await tester.pumpAndSettle();

      expect(
        ngx.requests.where((r) => r.uri.path == '/api/documents/'),
        hasLength(pages),
      );
      expect(find.text('View: By owner'), findsNothing);
    });

    testWidgets('without view_savedview there is no button', (tester) async {
      ngx.users[0] = FakeNgxUser(
        id: FakeNgxInstance.defaultUser.id,
        username: FakeNgxInstance.validUsername,
        password: FakeNgxInstance.validPassword,
        token: FakeNgxInstance.validToken,
        permissions: {...allNgxDocumentPermissions}..remove('view_savedview'),
      );
      ngx.savedViews = const [FakeNgxSavedView(id: 1, name: 'Bills')];
      await _openDocuments(tester, ngx: ngx);

      expect(
        ngx.requests.where((r) => r.uri.path == '/api/saved_views/'),
        isEmpty,
      );
      expect(find.byTooltip('Saved views'), findsNothing);
    });

    testWidgets('API v9: views in the sidebar come first', (tester) async {
      ngx.savedViews = const [
        FakeNgxSavedView(id: 1, name: 'Alpha'),
        FakeNgxSavedView(id: 2, name: 'Zeta', showInSidebar: true),
      ];
      await _openDocuments(tester, ngx: ngx);

      await _openSheet(tester);

      expect(_sheetRows(tester), ['Zeta', 'Alpha']);
      expect(
        ngx.requests.where((r) => r.uri.path == '/api/ui_settings/'),
        hasLength(1),
      );
    });

    testWidgets('API v10: the UI settings say which views are in the '
        'sidebar', (tester) async {
      ngx
        ..version = '3.0.0'
        ..apiVersions = {9, 10}
        ..uiSettings = {
          'trash_delay': 30,
          'saved_views': {
            'sidebar_views_visible_ids': [2],
          },
        }
        ..savedViews = const [
          FakeNgxSavedView(id: 1, name: 'Alpha'),
          FakeNgxSavedView(id: 2, name: 'Zeta'),
        ];
      await _openDocuments(tester, ngx: ngx);

      await _openSheet(tester);

      expect(_sheetRows(tester), ['Zeta', 'Alpha']);
    });
  });
}
