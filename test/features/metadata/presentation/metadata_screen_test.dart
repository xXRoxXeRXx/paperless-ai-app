import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/fake_credential_store.dart';
import '../../../support/fake_instance.dart';
import '../../../support/test_app.dart';

Future<void> _openMetadata(
  WidgetTester tester,
  FakeInstance instance, {
  Locale locale = const Locale('en'),
}) async {
  await pumpTestApp(
    tester,
    locale: locale,
    instance: instance,
    store: FakeCredentialStore(fakeInstanceCredentials),
  );
  await tester.tap(find.byTooltip('Open navigation menu'));
  await tester.pumpAndSettle();
  await tester.tap(
    find.text(locale.languageCode == 'de' ? 'Metadaten' : 'Metadata'),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('switches between Tags, Correspondents and Document types', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..tags = const [
        FakeMetadataItem(
          5,
          'Invoice',
          documentCount: 3,
          libraryId: 1,
          color: '#a6cee3',
        ),
      ]
      ..correspondents = const [
        FakeMetadataItem(3, 'ACME Corp', documentCount: 4, libraryId: 1),
      ]
      ..documentTypes = const [
        FakeMetadataItem(1, 'Bill', documentCount: 2, libraryId: 1),
      ];

    await _openMetadata(tester, instance);

    expect(find.text('Invoice'), findsOneWidget);
    expect(find.text('Household · 3 documents'), findsOneWidget);

    await tester.tap(find.text('Correspondents'));
    await tester.pumpAndSettle();
    expect(find.text('ACME Corp'), findsOneWidget);
    expect(find.text('Household · 4 documents'), findsOneWidget);

    await tester.tap(find.text('Document types'));
    await tester.pumpAndSettle();
    expect(find.text('Bill'), findsOneWidget);
    expect(find.text('Household · 2 documents'), findsOneWidget);
  });

  testWidgets('creates a new tag with colour and shows it in the list', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..tags = const [
        FakeMetadataItem(5, 'Invoice', documentCount: 1, libraryId: 1),
      ];

    await _openMetadata(tester, instance);

    await tester.tap(find.byTooltip('New tag'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, 'Warranty');
    await tester.tap(find.byTooltip('Colour #ef4444'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    expect(find.text('Warranty'), findsOneWidget);
    expect(
      instance.tags.any((t) => t.name == 'Warranty' && t.color == '#ef4444'),
      isTrue,
    );
  });

  testWidgets('edits an existing correspondent', (tester) async {
    final instance = FakeInstance()
      ..correspondents = const [
        FakeMetadataItem(3, 'ACME Corp', documentCount: 2, libraryId: 1),
      ];

    await _openMetadata(tester, instance);
    await tester.tap(find.text('Correspondents'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('ACME Corp'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, 'ACME GmbH');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('ACME GmbH'), findsOneWidget);
    expect(find.text('ACME Corp'), findsNothing);
  });

  testWidgets('deletes a tag with document count confirmation', (tester) async {
    final instance = FakeInstance()
      ..tags = const [
        FakeMetadataItem(5, 'Invoice', documentCount: 3, libraryId: 1),
      ];

    await _openMetadata(tester, instance);

    await tester.tap(find.byTooltip('Entry actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Delete tag?'), findsOneWidget);
    expect(find.textContaining('used by 3 documents'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Invoice'), findsNothing);
    expect(find.text('No tags yet'), findsOneWidget);
  });

  testWidgets('filters entries by search and by Library', (tester) async {
    final instance = FakeInstance()
      ..tags = const [
        FakeMetadataItem(5, 'Invoice', documentCount: 1, libraryId: 1),
        FakeMetadataItem(7, 'Family Trip', documentCount: 2, libraryId: 3),
      ];

    await _openMetadata(tester, instance);

    expect(find.text('Invoice'), findsOneWidget);
    expect(find.text('Family Trip'), findsOneWidget);

    // Search filters by name.
    await tester.enterText(find.byType(SearchBar), 'trip');
    await tester.pumpAndSettle();
    expect(find.text('Family Trip'), findsOneWidget);
    expect(find.text('Invoice'), findsNothing);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();

    // Library filter scopes to one Library and hides FAB on viewer-only Library.
    await tester.tap(find.text('All libraries'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Family').last);
    await tester.pumpAndSettle();

    expect(find.text('Family Trip'), findsOneWidget);
    expect(find.text('Invoice'), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);
  });

  testWidgets('hides write controls when API Key lacks metadata scope', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'read'})
      ..tags = const [
        FakeMetadataItem(5, 'Invoice', documentCount: 1, libraryId: 1),
      ];

    await _openMetadata(tester, instance);

    expect(find.text('Invoice'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.byTooltip('Entry actions'), findsNothing);
  });

  testWidgets('works in Companion Mode without Library controls', (
    tester,
  ) async {
    final instance = FakeInstance(archiveMode: FakeArchiveMode.paperless)
      ..tags = const [FakeMetadataItem(5, 'Invoice', documentCount: 2)];

    await _openMetadata(tester, instance);

    expect(find.text('All libraries'), findsNothing);
    expect(find.text('Invoice'), findsOneWidget);
    expect(find.text('2 documents'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);
  });
}
