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

  testWidgets('a Document the user may not change offers no editing', (
    tester,
  ) async {
    await _openDocument(tester, _instance(), 'Shared with me');
    await _openMenu(tester);

    expect(find.text('Edit details'), findsNothing);
    expect(find.text('Delete'), findsOneWidget);
  });

  testWidgets('without change_document no Document can be edited', (
    tester,
  ) async {
    final ngx = _instance()
      ..users[0] = _userWith(
        allNgxDocumentPermissions.difference({'documents.change_document'}),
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
        allNgxDocumentPermissions.difference({'documents.delete_document'}),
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
      find.textContaining('No permission for this Document.'),
      findsOneWidget,
    );
  });

  testWidgets('several Documents are not offered for a bulk edit', (
    tester,
  ) async {
    await _openDocuments(tester, _instance());

    await tester.longPress(find.text('Power bill'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Delete selected'), findsOneWidget);
    expect(find.byTooltip('Edit selected'), findsNothing);
  });
}
