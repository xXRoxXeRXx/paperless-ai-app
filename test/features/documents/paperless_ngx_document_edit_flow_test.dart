import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
  apiKey: FakeNgxInstance.validToken,
  instanceType: InstanceType.paperlessNgx,
);

FakeNgxUser _userWith(Set<String> permissions) => FakeNgxUser(
  id: 3,
  username: FakeNgxInstance.validUsername,
  password: FakeNgxInstance.validPassword,
  token: FakeNgxInstance.validToken,
  permissions: permissions,
);

FakeNgxInstance _instance() => FakeNgxInstance()
  ..tags = const [FakeNgxItem(id: 1, name: 'Invoice')]
  ..documents = [
    FakeNgxDocument(id: 1, title: 'Power bill', tags: [1]),
    FakeNgxDocument(id: 2, title: 'Shared with me', userCanChange: false),
    FakeNgxDocument(id: 3, title: 'Not mine', owner: 9, userCanDelete: false),
  ];

Future<void> _openDocuments(WidgetTester tester, FakeNgxInstance ngx) async {
  await pumpTestApp(
    tester,
    locale: const Locale('en'),
    httpAdapter: ngx,
    store: FakeCredentialStore(_credentials),
  );
  await tester.tap(find.text('Documents'));
  await tester.pumpAndSettle();
}

Future<void> _openDocument(
  WidgetTester tester,
  FakeNgxInstance ngx,
  String title,
) async {
  await _openDocuments(tester, ngx);
  await tester.tap(find.text(title));
  await tester.pumpAndSettle();
}

Future<void> _openMenu(WidgetTester tester) async {
  await tester.tap(find.byTooltip('More actions'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('editing the title saves it on Paperless-ngx', (tester) async {
    final ngx = _instance();
    await _openDocument(tester, ngx, 'Power bill');
    await _openMenu(tester);
    await tester.tap(find.text('Edit details'));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, 'Title'), 'Energy');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final patch = ngx.requests.singleWhere((r) => r.method == 'PATCH');
    expect(patch.uri.path, '/api/documents/1/');
    expect(patch.data, {'title': 'Energy'});
    expect(find.text('Changes saved.'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('Energy')),
      findsOneWidget,
    );
  });

  testWidgets(
    'a Document the user may not change offers no editing or deleting',
    (tester) async {
      await _openDocument(tester, _instance(), 'Shared with me');
      await _openMenu(tester);

      expect(find.text('Edit details'), findsNothing);
      expect(find.text('Delete'), findsNothing);
    },
  );

  testWidgets('without change_document no Document can be edited', (
    tester,
  ) async {
    final ngx = _instance()
      ..users[0] = _userWith(
        allNgxDocumentPermissions.difference({'change_document'}),
      );
    await _openDocument(tester, ngx, 'Power bill');
    await _openMenu(tester);

    expect(find.text('Edit details'), findsNothing);
  });

  testWidgets('without delete_document no Document can be deleted', (
    tester,
  ) async {
    final ngx = _instance()
      ..users[0] = _userWith(
        allNgxDocumentPermissions.difference({'delete_document'}),
      );
    await _openDocument(tester, ngx, 'Power bill');
    await _openMenu(tester);

    expect(find.text('Edit details'), findsOneWidget);
    expect(find.text('Delete'), findsNothing);
  });

  testWidgets('deleting moves the Document to the trash of Paperless-ngx', (
    tester,
  ) async {
    final ngx = _instance();
    await _openDocuments(tester, ngx);

    await tester.drag(find.text('Power bill'), const Offset(-400, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(ngx.trashed.single.id, 1);
    expect(find.text('Power bill'), findsNothing);
    expect(find.text('Document deleted.'), findsOneWidget);
  });

  testWidgets('a Document the user may not change offers no Delete in the '
      'list, by swipe or to screen readers', (tester) async {
    final semantics = tester.ensureSemantics();
    final ngx = _instance();
    await _openDocuments(tester, ngx);

    bool offersDelete(String title) {
      final id = CustomSemanticsAction.getIdentifier(
        const CustomSemanticsAction(label: 'Delete'),
      );
      return find.semantics
          .byPredicate(
            (node) =>
                node.label.contains(title) &&
                (node.getSemanticsData().customSemanticsActionIds?.contains(
                      id,
                    ) ??
                    false),
          )
          .evaluate()
          .isNotEmpty;
    }

    expect(offersDelete('Power bill'), isTrue);
    expect(offersDelete('Shared with me'), isFalse);

    await tester.drag(find.text('Shared with me'), const Offset(-400, 0));
    await tester.pumpAndSettle();

    expect(find.text('Delete'), findsNothing);
    expect(find.text('Shared with me'), findsOneWidget);
    expect(ngx.requests.where((r) => r.method == 'DELETE'), isEmpty);
    semantics.dispose();
  });

  testWidgets('a selected Document the user may not change disables Delete', (
    tester,
  ) async {
    await _openDocuments(tester, _instance());
    VoidCallback? onDelete() => tester
        .widget<IconButton>(
          find.widgetWithIcon(IconButton, Icons.delete_outline),
        )
        .onPressed;

    await tester.longPress(find.text('Power bill'));
    await tester.pumpAndSettle();
    expect(onDelete(), isNotNull);

    await tester.tap(find.text('Shared with me'));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
    expect(onDelete(), isNull);
  });

  testWidgets('a Document the user may not delete says so', (tester) async {
    final ngx = _instance();
    await _openDocuments(tester, ngx);

    await tester.drag(find.text('Not mine'), const Offset(-400, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(ngx.trashed, isEmpty);
    expect(find.text('Not mine'), findsOneWidget);
    expect(
      find.textContaining('No permission for this document.'),
      findsOneWidget,
    );
  });

  group('bulk edit', () {
    FakeNgxInstance bulkInstance() => _instance()
      ..tags = const [
        FakeNgxItem(id: 1, name: 'Invoice'),
        FakeNgxItem(id: 2, name: 'Tax'),
      ]
      ..correspondents = const [FakeNgxItem(id: 5, name: 'ACME')]
      ..documents[2].correspondent = 5;

    Future<void> select(
      WidgetTester tester,
      FakeNgxInstance ngx,
      List<String> titles,
    ) async {
      await _openDocuments(tester, ngx);
      await tester.longPress(find.text(titles.first));
      await tester.pumpAndSettle();
      for (final title in titles.skip(1)) {
        await tester.tap(find.text(title));
        await tester.pumpAndSettle();
      }
    }

    Future<void> runAction(WidgetTester tester, String label) async {
      await tester.tap(find.byTooltip('Edit selected'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    testWidgets('adds tags to every selected Document', (tester) async {
      final ngx = bulkInstance();
      await select(tester, ngx, ['Power bill', 'Not mine']);

      await runAction(tester, 'Add tags');
      await tester.tap(find.widgetWithText(CheckboxListTile, 'Tax'));
      await tester.pump();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      expect(ngx.bulkEdits.single, {
        'documents': unorderedEquals([1, 3]),
        'method': 'modify_tags',
        'parameters': {
          'add_tags': [2],
          'remove_tags': <int>[],
        },
      });
      expect(ngx.documents[0].tags, [1, 2]);
      expect(ngx.documents[2].tags, [2]);
      expect(find.text('2 documents changed.'), findsOneWidget);
    });

    testWidgets('clears the correspondent', (tester) async {
      final ngx = bulkInstance();
      await select(tester, ngx, ['Not mine']);

      await runAction(tester, 'Set correspondent');
      await tester.tap(find.text('None'));
      await tester.pump();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      expect(ngx.bulkEdits.single['parameters'], {'correspondent': null});
      expect(ngx.documents[2].correspondent, isNull);
      expect(find.text('1 document changed.'), findsOneWidget);
    });

    testWidgets('a refusal fails every selected Document', (tester) async {
      final ngx = bulkInstance();
      await select(tester, ngx, ['Power bill', 'Not mine']);
      // Paperless-ngx refuses although the list allowed it.
      ngx.documents[2].userCanChange = false;

      await runAction(tester, 'Add tags');
      await tester.tap(find.widgetWithText(CheckboxListTile, 'Tax'));
      await tester.pump();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          '2 of 2 documents could not be changed. '
          'No permission for at least one of the selected documents.',
        ),
        findsOneWidget,
      );
      expect(find.text('2 selected'), findsOneWidget);
      expect(ngx.documents[0].tags, [1]);
    });

    testWidgets('a Document the user may not change blocks the bulk edit', (
      tester,
    ) async {
      final ngx = bulkInstance();
      await select(tester, ngx, ['Power bill', 'Shared with me']);

      expect(find.text('2 selected'), findsOneWidget);
      await tester.tap(find.byTooltip('Edit selected'));
      await tester.pumpAndSettle();
      expect(find.text('Add tags'), findsNothing);
    });
  });
}
