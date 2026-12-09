import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

import '../../../support/fake_credential_store.dart';
import '../../../support/fake_ngx_instance.dart';
import '../../../support/test_app.dart';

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
  ..tags = const [
    FakeNgxItem(id: 1, name: 'Finance', color: '#00ff00'),
    FakeNgxItem(id: 2, name: 'Tax', parent: 1),
    FakeNgxItem(id: 3, name: 'Shared', userCanChange: false),
  ]
  ..correspondents = const [FakeNgxItem(id: 5, name: 'ACME')]
  ..documentTypes = const [FakeNgxItem(id: 7, name: 'Bill')];

Future<void> _openMetadata(WidgetTester tester, FakeNgxInstance ngx) async {
  await pumpTestApp(
    tester,
    locale: const Locale('en'),
    httpAdapter: ngx,
    store: FakeCredentialStore(_credentials),
  );
  await tester.tap(find.byTooltip('Open navigation menu'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Metadata'));
  await tester.pumpAndSettle();
}

Finder _actionsOf(String name) => find.descendant(
  of: find.ancestor(of: find.text(name), matching: find.byType(ListTile)),
  matching: find.byTooltip('Entry actions'),
);

Future<void> _openActions(WidgetTester tester, String name) async {
  await tester.tap(_actionsOf(name));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('creates a tag with a colour, without a "no colour" choice', (
    tester,
  ) async {
    final ngx = _instance();
    await _openMetadata(tester, ngx);

    await tester.tap(find.byTooltip('New tag'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('No colour'), findsNothing);
    await tester.enterText(find.byType(TextField).last, 'Warranty');
    await tester.tap(find.byTooltip('Colour #ef4444'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    expect(find.text('Warranty'), findsOneWidget);
    expect(ngx.created['/api/tags/']!.single, {
      'name': 'Warranty',
      'matching_algorithm': 6,
      'color': '#ef4444',
    });
  });

  testWidgets('renames a correspondent', (tester) async {
    final ngx = _instance();
    await _openMetadata(tester, ngx);
    await tester.tap(find.text('Correspondents'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('ACME'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'ACME GmbH');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('ACME GmbH'), findsOneWidget);
    expect(ngx.correspondents.single.name, 'ACME GmbH');
  });

  testWidgets('deletes a document type', (tester) async {
    final ngx = _instance();
    await _openMetadata(tester, ngx);
    await tester.tap(find.text('Document types'));
    await tester.pumpAndSettle();

    await _openActions(tester, 'Bill');
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(ngx.documentTypes, isEmpty);
    expect(find.text('Bill'), findsNothing);
  });

  testWidgets('deleting a tag with child tags warns that they go too', (
    tester,
  ) async {
    final ngx = _instance();
    await _openMetadata(tester, ngx);

    await _openActions(tester, 'Finance');
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('This also deletes its child tag.'),
      findsOneWidget,
    );

    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(ngx.tags.map((t) => t.name), ['Shared']);
  });

  testWidgets('a name that exists already is explained', (tester) async {
    await _openMetadata(tester, _instance());

    await tester.tap(find.byTooltip('New tag'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Tax');
    await tester.pump();
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('This name already exists. Choose another one.'),
      findsOneWidget,
    );
  });

  testWidgets('an item the user may not change has no actions', (tester) async {
    await _openMetadata(tester, _instance());

    expect(_actionsOf('Shared'), findsNothing);
    expect(_actionsOf('Finance'), findsOneWidget);
  });

  testWidgets('the controls follow the permissions of each kind', (
    tester,
  ) async {
    final ngx = _instance()
      ..users[0] = _userWith({
        'documents.view_document',
        'documents.view_tag',
        'documents.view_correspondent',
        'documents.view_documenttype',
        'documents.change_tag',
        'documents.add_correspondent',
      });
    await _openMetadata(tester, ngx);

    // Tags: rename only.
    expect(find.byTooltip('New tag'), findsNothing);
    await _openActions(tester, 'Finance');
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Delete'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    // Correspondents: add only.
    await tester.tap(find.text('Correspondents'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('New correspondent'), findsOneWidget);
    expect(_actionsOf('ACME'), findsNothing);

    // Document types: nothing.
    await tester.tap(find.text('Document types'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('New document type'), findsNothing);
    expect(_actionsOf('Bill'), findsNothing);
  });
}
