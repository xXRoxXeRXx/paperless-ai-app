import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

/// Starts connected to [instance] on a tall surface, opens the Document
/// list and taps the Document titled [title].
Future<void> _openDocument(
  WidgetTester tester,
  FakeInstance instance, {
  String title = 'Invoice ACME 2026-10',
}) async {
  tester.view.physicalSize = Size(
    tester.view.physicalSize.width,
    tester.view.physicalSize.height * 4,
  );
  addTearDown(tester.view.resetPhysicalSize);
  await pumpTestApp(
    tester,
    instance: instance,
    store: FakeCredentialStore(_credentials),
  );
  await tester.tap(find.text('Documents'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(title));
  await tester.pumpAndSettle();
}

Future<void> _openEditSheet(WidgetTester tester) async {
  await tester.tap(find.byTooltip('More actions'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Edit details'));
  await tester.pumpAndSettle();
}

Finder _titleField() => find.widgetWithText(TextField, 'Title');

void main() {
  testWidgets('changing the title saves it and updates the Document', (
    tester,
  ) async {
    final instance = FakeInstance();
    await _openDocument(tester, instance);
    await _openEditSheet(tester);

    expect(find.text('Invoice ACME 2026-10'), findsWidgets);
    await tester.enterText(_titleField(), 'Power bill');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(instance.documentEditRequests.single, {'title': 'Power bill'});
    expect(find.text('Changes saved.'), findsOneWidget);
    expect(find.text('Edit details'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Power bill'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('an empty title is not saved', (tester) async {
    final instance = FakeInstance();
    await _openDocument(tester, instance);
    await _openEditSheet(tester);

    await tester.enterText(_titleField(), '  ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a title.'), findsOneWidget);
    expect(instance.documentEditRequests, isEmpty);
  });

  testWidgets('picks another correspondent, or none', (tester) async {
    final instance = FakeInstance()
      ..correspondents = const [
        FakeMetadataItem(3, 'ACME Corp'),
        FakeMetadataItem(4, 'City Power'),
      ];
    await _openDocument(tester, instance);
    await _openEditSheet(tester);

    await tester.tap(find.text('Correspondent'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('City Power'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('City Power'), findsOneWidget);

    await tester.tap(find.text('Document type'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('None').last);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(instance.documentEditRequests.single, {
      'correspondent': 'City Power',
      'documentType': null,
    });
  });

  testWidgets('the tag picker narrows by name and sends every tag', (
    tester,
  ) async {
    final instance = FakeInstance();
    await _openDocument(tester, instance);
    await _openEditSheet(tester);

    expect(find.text('Invoice, Tax'), findsOneWidget);
    await tester.tap(find.text('Tags'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'inv');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(CheckboxListTile, 'Tax'), findsNothing);
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Invoice'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Tax'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(instance.documentEditRequests.single, {
      'tags': ['Tax'],
    });
  });

  testWidgets('reads the names again, so a tag added meanwhile is kept', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(42, title: 'Invoice ACME 2026-10', tags: [5, 9]),
      ];
    await _openDocument(tester, instance);
    instance.tags = [...instance.tags, const FakeMetadataItem(9, 'Urgent')];
    await _openEditSheet(tester);

    expect(find.text('Invoice, Urgent'), findsOneWidget);
    await tester.tap(find.text('Tags'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Tax'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(instance.documentEditRequests.single, {
      'tags': ['Invoice', 'Urgent', 'Tax'],
    });
  });

  testWidgets('tags without a known name cannot be changed, so none is lost', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(42, title: 'Invoice ACME 2026-10', tags: [5, 9]),
      ];
    await _openDocument(tester, instance);
    await _openEditSheet(tester);

    await tester.tap(find.text('Tags'));
    await tester.pumpAndSettle();

    expect(find.text('Search tags'), findsNothing);
    await tester.enterText(_titleField(), 'Power bill');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(instance.documentEditRequests.single, {'title': 'Power bill'});
  });

  testWidgets('a failed save keeps the sheet open and says why', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..failRequest = (r) => r.method == 'PATCH' ? 500 : null;
    await _openDocument(tester, instance);
    await _openEditSheet(tester);

    await tester.enterText(_titleField(), 'Power bill');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Could not save the changes.'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
  });

  testWidgets('moves the Document to another writable Library', (tester) async {
    final instance = FakeInstance()
      ..libraries = const [
        FakeLibrary(id: 1, name: 'Household', role: 'editor'),
        FakeLibrary(id: 2, name: 'Work', role: 'owner'),
        FakeLibrary(id: 3, name: 'Family', role: 'viewer'),
      ];
    await _openDocument(tester, instance);
    await _openEditSheet(tester);

    await tester.tap(find.byTooltip('Choose Library'));
    await tester.pumpAndSettle();
    expect(find.text('Family'), findsNothing);
    await tester.tap(find.text('Work').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(instance.documentEditRequests.single, {'libraryId': 2});
  });

  testWidgets('no Edit details for a Document in a viewer-only Library', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..libraries = const [
        FakeLibrary(id: 1, name: 'Household', role: 'viewer'),
      ];
    await _openDocument(tester, instance);

    await tester.tap(find.byTooltip('More actions'));
    await tester.pumpAndSettle();

    expect(find.text('Edit details'), findsNothing);
  });

  testWidgets('no Edit details without the write scope', (tester) async {
    final instance = FakeInstance();
    instance.keys[FakeInstance.validKey] = const FakeApiKey(
      scopes: {'read', 'upload', 'chat'},
    );
    await _openDocument(tester, instance);

    await tester.tap(find.byTooltip('More actions'));
    await tester.pumpAndSettle();

    expect(find.text('Edit details'), findsNothing);
  });
}
