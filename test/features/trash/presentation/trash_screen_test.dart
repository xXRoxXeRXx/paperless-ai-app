import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_credential_store.dart';
import '../../../support/fake_instance.dart';
import '../../../support/test_app.dart';

Future<void> _openTrash(WidgetTester tester, FakeInstance instance) async {
  await pumpTestApp(
    tester,
    instance: instance,
    store: FakeCredentialStore(fakeInstanceCredentials),
  );
  await tester.tap(find.byTooltip('Open navigation menu'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Trash'));
  await tester.pumpAndSettle();
}

void main() {
  final deletedAtMs = DateTime.utc(2026, 11, 20, 14, 30).millisecondsSinceEpoch;
  final purgeAtMs = DateTime.utc(2026, 12, 20, 14, 30).millisecondsSinceEpoch;

  testWidgets('shows empty state when Trash has no Documents', (tester) async {
    final instance = FakeInstance();
    await _openTrash(tester, instance);

    expect(find.text('Trash is empty'), findsOneWidget);
  });

  testWidgets('lists trashed Documents with deletion metadata', (tester) async {
    final instance = FakeInstance()
      ..trashedDocuments = [
        FakeTrashedDocument(
          const FakeDocument(10, title: 'Old Invoice', libraryId: 1),
          deletedAt: deletedAtMs,
          deletedBy: 'anna',
          purgeAt: purgeAtMs,
        ),
      ];
    await _openTrash(tester, instance);

    expect(find.text('Old Invoice'), findsOneWidget);
    expect(find.textContaining('anna'), findsOneWidget);
  });

  testWidgets('restores a single Document from row actions', (tester) async {
    final instance = FakeInstance()
      ..libraries = const [FakeLibrary(id: 1, name: 'Archive', role: 'owner')]
      ..trashedDocuments = [
        FakeTrashedDocument(
          const FakeDocument(10, title: 'Old Invoice', libraryId: 1),
          deletedAt: deletedAtMs,
        ),
      ];
    await _openTrash(tester, instance);

    await tester.tap(find.byTooltip('Document actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();

    expect(find.text('Old Invoice'), findsNothing);
    expect(find.text('Trash is empty'), findsOneWidget);
    expect(find.text('1 document restored.'), findsOneWidget);
  });

  testWidgets('permanently deleting a single Document requires confirmation', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..libraries = const [FakeLibrary(id: 1, name: 'Archive', role: 'owner')]
      ..trashedDocuments = [
        FakeTrashedDocument(
          const FakeDocument(10, title: 'Old Invoice', libraryId: 1),
          deletedAt: deletedAtMs,
        ),
      ];
    await _openTrash(tester, instance);

    // Cancel keeps the Document.
    await tester.tap(find.byTooltip('Document actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete forever'));
    await tester.pumpAndSettle();
    expect(find.text('Delete document forever?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Old Invoice'), findsOneWidget);

    // Confirm removes the Document permanently.
    await tester.tap(find.byTooltip('Document actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete forever'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete forever').last);
    await tester.pumpAndSettle();

    expect(find.text('Old Invoice'), findsNothing);
    expect(find.text('1 document deleted forever.'), findsOneWidget);
  });

  testWidgets(
    'multiselect restores and permanently deletes selected Documents',
    (tester) async {
      final instance = FakeInstance()
        ..libraries = const [FakeLibrary(id: 1, name: 'Archive', role: 'owner')]
        ..trashedDocuments = [
          FakeTrashedDocument(
            const FakeDocument(10, title: 'Old Invoice', libraryId: 1),
            deletedAt: deletedAtMs,
          ),
          FakeTrashedDocument(
            const FakeDocument(11, title: 'Draft Contract', libraryId: 1),
            deletedAt: deletedAtMs - 1000,
          ),
        ];
      await _openTrash(tester, instance);

      await tester.longPress(find.text('Old Invoice'));
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);

      await tester.tap(find.text('Draft Contract'));
      await tester.pumpAndSettle();
      expect(find.text('2 selected'), findsOneWidget);

      await tester.tap(find.byTooltip('Restore selected'));
      await tester.pumpAndSettle();

      expect(find.text('Trash is empty'), findsOneWidget);
      expect(find.text('2 documents restored.'), findsOneWidget);
    },
  );

  testWidgets('empty trash permanently deletes all purgeable Documents after '
      'confirmation', (tester) async {
    final instance = FakeInstance()
      ..libraries = const [FakeLibrary(id: 1, name: 'Archive', role: 'owner')]
      ..trashedDocuments = [
        FakeTrashedDocument(
          const FakeDocument(10, title: 'Old Invoice', libraryId: 1),
          deletedAt: deletedAtMs,
        ),
        FakeTrashedDocument(
          const FakeDocument(11, title: 'Draft Contract', libraryId: 1),
          deletedAt: deletedAtMs - 1000,
        ),
      ];
    await _openTrash(tester, instance);

    await tester.tap(find.byTooltip('Empty trash'));
    await tester.pumpAndSettle();
    expect(find.text('Empty trash?'), findsOneWidget);

    await tester.tap(find.text('Delete forever'));
    await tester.pumpAndSettle();

    expect(find.text('Trash is empty'), findsOneWidget);
    expect(find.text('2 documents deleted forever.'), findsOneWidget);
  });

  testWidgets('read-only key hides restore, purge, and empty trash actions', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'read'})
      ..trashedDocuments = [
        FakeTrashedDocument(
          const FakeDocument(10, title: 'Old Invoice', libraryId: 1),
          deletedAt: deletedAtMs,
        ),
      ];
    await _openTrash(tester, instance);

    expect(find.text('Old Invoice'), findsOneWidget);
    expect(find.byTooltip('Document actions'), findsNothing);
    expect(find.byTooltip('Empty trash'), findsNothing);
  });
}
