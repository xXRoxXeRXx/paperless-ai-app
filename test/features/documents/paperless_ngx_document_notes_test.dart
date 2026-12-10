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

FakeNgxInstance _instance({bool userCanChange = true}) =>
    FakeNgxInstance()
      ..documents = [
        FakeNgxDocument(
          id: 1,
          title: 'Invoice',
          userCanChange: userCanChange,
          notes: const [
            FakeNgxNote(
              id: 10,
              note: 'Paid by bank transfer',
              username: 'alex',
              firstName: 'Alex',
              lastName: 'Smith',
            ),
          ],
        ),
      ];

Future<void> _openDocument(WidgetTester tester, FakeNgxInstance ngx) async {
  tester.view.physicalSize = Size(
    tester.view.physicalSize.width,
    tester.view.physicalSize.height * 4,
  );
  addTearDown(tester.view.resetPhysicalSize);
  await pumpTestApp(
    tester,
    locale: const Locale('en'),
    httpAdapter: ngx,
    store: FakeCredentialStore(_credentials),
  );
  await tester.tap(find.text('Documents'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Invoice'));
  await tester.pumpAndSettle();
}

Future<void> _openNotes(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Notes'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('lists the notes with their author and a count badge', (
    tester,
  ) async {
    await _openDocument(tester, _instance());

    expect(
      find.descendant(of: find.byType(Badge), matching: find.text('1')),
      findsOneWidget,
    );
    await _openNotes(tester);

    expect(find.text('Paid by bank transfer'), findsOneWidget);
    expect(find.textContaining('Alex Smith'), findsOneWidget);
  });

  testWidgets('adds a note', (tester) async {
    final ngx = _instance();
    await _openDocument(tester, ngx);
    await _openNotes(tester);

    await tester.enterText(find.byType(TextField), 'Filed away');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Add note'));
    await tester.pumpAndSettle();

    expect(ngx.requests.lastWhere((r) => r.method == 'POST').data, {
      'note': 'Filed away',
    });
    expect(find.text('Filed away'), findsOneWidget);
    expect(find.text('Note added.'), findsOneWidget);
    expect(ngx.documents.single.notes, hasLength(2));
  });

  testWidgets('deletes a note after confirmation', (tester) async {
    final ngx = _instance();
    await _openDocument(tester, ngx);
    await _openNotes(tester);

    await tester.tap(find.byTooltip('Delete note'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();

    expect(
      ngx.requests.lastWhere((r) => r.method == 'DELETE').uri.queryParameters,
      {'id': '10'},
    );
    expect(find.text('Paid by bank transfer'), findsNothing);
    expect(find.text('Note deleted.'), findsOneWidget);
    expect(ngx.documents.single.notes, isEmpty);
  });

  testWidgets('an error in a 200 answer shows as a failure', (tester) async {
    final ngx = _instance()..notesError = 'Something went wrong';
    await _openDocument(tester, ngx);
    await _openNotes(tester);

    expect(find.text('Could not load the notes'), findsOneWidget);
  });

  testWidgets('a Document the user may not change only shows its notes', (
    tester,
  ) async {
    await _openDocument(tester, _instance(userCanChange: false));
    await _openNotes(tester);

    expect(find.text('Paid by bank transfer'), findsOneWidget);
    expect(find.text('Add note'), findsNothing);
    expect(find.byTooltip('Delete note'), findsNothing);
  });

  testWidgets('without the add and delete permissions notes are read-only', (
    tester,
  ) async {
    final ngx = _instance()
      ..users[0] = _userWith({
        'documents.view_document',
        'documents.change_document',
        'documents.view_note',
      });
    await _openDocument(tester, ngx);
    await _openNotes(tester);

    expect(find.text('Paid by bank transfer'), findsOneWidget);
    expect(find.text('Add note'), findsNothing);
    expect(find.byTooltip('Delete note'), findsNothing);
  });

  testWidgets('without the view permission there is no Notes action', (
    tester,
  ) async {
    final ngx = _instance()..users[0] = _userWith({'documents.view_document'});
    await _openDocument(tester, ngx);

    expect(find.byTooltip('Notes'), findsNothing);
  });

  testWidgets('switching notes off in Paperless-ngx hides them', (
    tester,
  ) async {
    final ngx = _instance()..uiSettings = {'notes_enabled': false};
    await _openDocument(tester, ngx);

    expect(find.byTooltip('Notes'), findsNothing);
  });
}
