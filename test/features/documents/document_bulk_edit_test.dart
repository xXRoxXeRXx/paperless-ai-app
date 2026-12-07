import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/documents/presentation/document_multiselect.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

/// Opens the Document list on a tall surface and selects [titles].
Future<void> _select(
  WidgetTester tester,
  FakeInstance instance,
  List<String> titles,
) async {
  tester.view.physicalSize = Size(
    tester.view.physicalSize.width,
    tester.view.physicalSize.height * 3,
  );
  addTearDown(tester.view.resetPhysicalSize);
  await pumpTestApp(
    tester,
    instance: instance,
    store: FakeCredentialStore(_credentials),
  );
  await tester.tap(find.text('Documents'));
  await tester.pumpAndSettle();
  await tester.longPress(find.text(titles.first));
  await tester.pumpAndSettle();
  for (final title in titles.skip(1)) {
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
  }
}

Future<void> _runBulkAction(WidgetTester tester, String label) async {
  await tester.tap(find.byTooltip('Edit selected'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  final twoDocuments = [
    const FakeDocument(1, title: 'Doc A', tags: [5]),
    const FakeDocument(2, title: 'Doc B', tags: [5, 7]),
  ];

  testWidgets('adds tags to every selected Document', (tester) async {
    final instance = FakeInstance()..documents = twoDocuments;
    await _select(tester, instance, ['Doc A', 'Doc B']);

    await _runBulkAction(tester, 'Add tags');
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Tax'));
    await tester.pump();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    expect(instance.bulkEditRequests.single, {
      'addTags': ['Tax'],
    });
    expect(find.text('2 documents changed.'), findsOneWidget);
    expect(find.text('2 selected'), findsNothing);
  });

  testWidgets('removing tags offers the tags the selection carries', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(1, title: 'Doc A', tags: [5]),
      ]
      ..tags = const [
        FakeMetadataItem(5, 'Invoice'),
        FakeMetadataItem(7, 'Tax'),
      ];
    await _select(tester, instance, ['Doc A']);

    await _runBulkAction(tester, 'Remove tags');
    expect(find.widgetWithText(CheckboxListTile, 'Tax'), findsNothing);
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Invoice'));
    await tester.pump();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    expect(instance.bulkEditRequests.single, {
      'removeTags': ['Invoice'],
    });
  });

  testWidgets('sets the correspondent, or clears it with None', (tester) async {
    final instance = FakeInstance()..documents = twoDocuments;
    await _select(tester, instance, ['Doc A', 'Doc B']);

    await _runBulkAction(tester, 'Set correspondent');
    await tester.tap(find.text('None'));
    await tester.pump();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    expect(instance.bulkEditRequests.single, {'correspondent': null});
  });

  testWidgets('a single choice must be picked before it can be applied', (
    tester,
  ) async {
    final instance = FakeInstance()..documents = twoDocuments;
    await _select(tester, instance, ['Doc A']);

    await _runBulkAction(tester, 'Set correspondent');
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    expect(instance.bulkEditRequests, isEmpty);
    expect(find.text('Set correspondent'), findsOneWidget);
  });

  testWidgets('applying the picker after the selection ended changes '
      'nothing', (tester) async {
    final instance = FakeInstance()..documents = twoDocuments;
    await _select(tester, instance, ['Doc A', 'Doc B']);
    await _runBulkAction(tester, 'Add tags');
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Tax'));
    await tester.pump();

    // The selection ends under the open sheet, taking the button with it.
    ProviderScope.containerOf(tester.element(find.text('Apply')))
        .read(documentMultiselectProvider.notifier)
        .clear();
    await tester.pump();
    expect(find.byTooltip('Edit selected'), findsNothing);
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    // Neither a result nor an error to report: no edit was attempted.
    expect(find.byType(SnackBar), findsNothing);
    expect(instance.bulkEditRequests, isEmpty);
  });

  testWidgets('dismissing the picker changes nothing', (tester) async {
    final instance = FakeInstance()..documents = twoDocuments;
    await _select(tester, instance, ['Doc A']);

    await _runBulkAction(tester, 'Set document type');
    await tester.tap(find.text('Bill'));
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(instance.bulkEditRequests, isEmpty);
    expect(find.text('1 selected'), findsOneWidget);
  });

  testWidgets('keeps the Documents that could not be changed selected', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..documents = twoDocuments
      ..failEditIds = {2};
    await _select(tester, instance, ['Doc A', 'Doc B']);

    await _runBulkAction(tester, 'Set document type');
    await tester.tap(find.text('Bill'));
    await tester.pump();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        '1 of 2 documents could not be changed. '
        'Not allowed to change this document',
      ),
      findsOneWidget,
    );
    expect(find.text('1 selected'), findsOneWidget);
  });

  testWidgets('across Libraries only the names every Library has are '
      'offered', (tester) async {
    final instance = FakeInstance()
      ..libraries = const [
        FakeLibrary(id: 1, name: 'Household', role: 'editor'),
        FakeLibrary(id: 2, name: 'Work', role: 'editor'),
      ]
      ..documents = const [
        FakeDocument(1, title: 'Doc A', libraryId: 1, tags: []),
        FakeDocument(2, title: 'Doc B', libraryId: 2, tags: []),
      ]
      ..tags = const [
        FakeMetadataItem(5, 'Invoice', libraryId: 1),
        FakeMetadataItem(6, 'Shared', libraryId: 1),
        FakeMetadataItem(16, 'Shared', libraryId: 2),
        FakeMetadataItem(17, 'Projects', libraryId: 2),
      ];
    await _select(tester, instance, ['Doc A', 'Doc B']);

    await _runBulkAction(tester, 'Add tags');

    expect(find.widgetWithText(CheckboxListTile, 'Shared'), findsOneWidget);
    expect(find.widgetWithText(CheckboxListTile, 'Invoice'), findsNothing);
    expect(find.widgetWithText(CheckboxListTile, 'Projects'), findsNothing);
  });

  testWidgets('a key without the write scope gets no bulk edit', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..documents = twoDocuments
      ..keys[FakeInstance.validKey] = const FakeApiKey(
        scopes: {'read', 'delete'},
      );
    await _select(tester, instance, ['Doc A']);

    expect(find.text('1 selected'), findsOneWidget);
    expect(find.byTooltip('Edit selected'), findsNothing);
  });

  testWidgets('bulk edit is off while a viewer-only Document is selected', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(1, title: 'Doc A', libraryId: 1),
        FakeDocument(2, title: 'Doc B', libraryId: 3),
      ]
      ..version = '4.8.1';
    await _select(tester, instance, ['Doc A', 'Doc B']);

    expect(find.text('2 selected'), findsOneWidget);
    await tester.tap(find.byTooltip('Edit selected'));
    await tester.pumpAndSettle();
    expect(find.text('Add tags'), findsNothing);
  });
}
