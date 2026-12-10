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

FakeNgxInstance _instance() => FakeNgxInstance()
  ..uiSettings = {'trash_delay': 14}
  ..trashed = [
    FakeNgxDocument(
      id: 10,
      title: 'Old invoice',
      owner: null,
      deletedAt: '2026-12-01T10:00:00Z',
    ),
    FakeNgxDocument(
      id: 11,
      title: 'Draft contract',
      owner: 3,
      deletedAt: '2026-12-02T10:00:00Z',
    ),
  ];

Future<void> _openMenu(WidgetTester tester, FakeNgxInstance ngx) async {
  await pumpTestApp(
    tester,
    locale: const Locale('en'),
    httpAdapter: ngx,
    store: FakeCredentialStore(_credentials),
  );
  await tester.tap(find.byTooltip('Open navigation menu'));
  await tester.pumpAndSettle();
}

Future<void> _openTrash(WidgetTester tester, FakeNgxInstance ngx) async {
  await _openMenu(tester, ngx);
  await tester.tap(find.text('Trash'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('lists the trash with the day each Document is removed', (
    tester,
  ) async {
    await _openTrash(tester, _instance());

    expect(find.text('Draft contract'), findsOneWidget);
    expect(find.text('Old invoice'), findsOneWidget);
    expect(find.textContaining('Removed Dec 15, 2026'), findsOneWidget);
    expect(find.textContaining('Removed Dec 16, 2026'), findsOneWidget);
  });

  testWidgets('restores a Document', (tester) async {
    final ngx = _instance();
    await _openTrash(tester, ngx);

    final row = find.ancestor(
      of: find.text('Old invoice'),
      matching: find.byType(ListTile),
    );
    await tester.tap(
      find.descendant(of: row, matching: find.byTooltip('Document actions')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();

    expect(find.text('Old invoice'), findsNothing);
    expect(find.text('1 document restored.'), findsOneWidget);
    expect(ngx.documents.map((d) => d.id), contains(10));
  });

  testWidgets('empties the trash after confirmation', (tester) async {
    final ngx = _instance();
    await _openTrash(tester, ngx);

    await tester.tap(find.byTooltip('Empty trash'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete forever'));
    await tester.pumpAndSettle();

    expect(ngx.trashed, isEmpty);
    expect(find.text('2 documents deleted forever.'), findsOneWidget);
    expect(
      find.textContaining('Paperless-ngx only shows documents you own'),
      findsOneWidget,
    );
  });

  testWidgets('empties Documents beyond the listed page too', (tester) async {
    final ngx = _instance()
      ..trashed = [
        for (var id = 100; id < 400; id++)
          FakeNgxDocument(
            id: id,
            title: 'Document $id',
            owner: null,
            deletedAt: '2026-12-01T10:00:00Z',
          ),
      ];
    await _openTrash(tester, ngx);

    await tester.tap(find.byTooltip('Empty trash'));
    await tester.pumpAndSettle();
    expect(find.textContaining('All 300 documents in Trash'), findsOneWidget);
    await tester.tap(find.text('Delete forever'));
    await tester.pumpAndSettle();

    final empty = ngx.requests.lastWhere(
      (r) => r.method == 'POST' && r.uri.path == '/api/trash/',
    );
    expect(empty.data, {'action': 'empty'});
    expect(ngx.trashed, isEmpty);
    expect(find.text('300 documents deleted forever.'), findsOneWidget);
  });

  testWidgets('a refusal is explained and keeps the Documents', (tester) async {
    final ngx = _instance();
    await _openTrash(tester, ngx);
    // Another user restored it meanwhile: Paperless-ngx refuses.
    ngx.trashed.removeWhere((d) => d.id == 11);

    await tester.longPress(find.text('Old invoice'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Draft contract'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Restore selected'));
    await tester.pumpAndSettle();

    expect(find.text('Old invoice'), findsOneWidget);
    expect(find.text('2 selected'), findsOneWidget);
    expect(ngx.trashed.single.id, 10);
  });

  testWidgets('without the delete permission there is no Trash', (
    tester,
  ) async {
    final ngx = _instance()
      ..users[0] = FakeNgxUser(
        id: 3,
        username: FakeNgxInstance.validUsername,
        password: FakeNgxInstance.validPassword,
        token: FakeNgxInstance.validToken,
        permissions: const {
          'documents.view_document',
          'documents.change_document',
        },
      );
    await _openMenu(tester, ngx);

    expect(find.text('Trash'), findsNothing);
  });
}
