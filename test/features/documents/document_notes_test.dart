import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/widgets/app_selectable_area.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

Map<String, Object?> _note({
  required int id,
  String text = 'Paid on 2 April by bank transfer',
  int createdAt = 1732800000000,
  String? author = 'Alice',
  bool canDelete = true,
}) => {
  'id': id,
  'text': text,
  'createdAt': createdAt,
  'author': ?author,
  'canDelete': canDelete,
};

Future<void> _openDocument(WidgetTester tester, FakeInstance instance) async {
  tester.view.physicalSize = Size(
    tester.view.physicalSize.width,
    tester.view.physicalSize.height * 4,
  );
  addTearDown(tester.view.resetPhysicalSize);
  await pumpTestApp(
    tester,
    locale: const Locale('en'),
    instance: instance,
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
  late FakeInstance instance;

  setUp(() {
    instance = FakeInstance()
      ..version = '4.8.1'
      ..documents = const [FakeDocument(42, title: 'Invoice')];
  });

  group('the Notes action in DocumentDetailScreen', () {
    testWidgets('is shown on Built-in Archive 4.8.1+ with read scope', (
      tester,
    ) async {
      await _openDocument(tester, instance);

      expect(find.byTooltip('Notes'), findsOneWidget);
    });

    testWidgets('shows a count badge when note_count is positive', (
      tester,
    ) async {
      instance.noteRecords[42] = [_note(id: 1), _note(id: 2)];
      await _openDocument(tester, instance);

      final badge = tester.widget<Badge>(find.byType(Badge));
      expect(badge.isLabelVisible, isTrue);
      expect(
        find.descendant(of: find.byType(Badge), matching: find.text('2')),
        findsOneWidget,
      );
    });

    testWidgets('is hidden on Paperless-AI 4.8.0', (tester) async {
      instance.version = '4.8.0';
      await _openDocument(tester, instance);

      expect(find.byTooltip('Notes'), findsNothing);
    });

    testWidgets('is hidden in Companion Mode even on 4.8.1+', (tester) async {
      instance.archiveMode = FakeArchiveMode.paperless;
      await _openDocument(tester, instance);

      expect(find.byTooltip('Notes'), findsNothing);
    });
  });

  group('DocumentNotesSheet', () {
    testWidgets('shows empty state when the Document has no notes', (
      tester,
    ) async {
      await _openDocument(tester, instance);
      await _openNotes(tester);

      expect(find.text('No notes yet'), findsOneWidget);
      expect(
        find.text('Notes are searchable across your archive.'),
        findsOneWidget,
      );
    });

    testWidgets('adds a note, clears the composer and updates the badge', (
      tester,
    ) async {
      await _openDocument(tester, instance);
      await _openNotes(tester);

      // Add button is disabled while empty.
      final addButton = find.widgetWithText(FilledButton, 'Add note');
      expect(tester.widget<FilledButton>(addButton).onPressed, isNull);

      await tester.enterText(
        find.byType(TextField),
        '  Paid by bank transfer  ',
      );
      await tester.pump();
      expect(tester.widget<FilledButton>(addButton).onPressed, isNotNull);

      await tester.tap(addButton);
      await tester.pumpAndSettle();

      expect(instance.noteRequests.single, {'text': 'Paid by bank transfer'});
      expect(find.text('No notes yet'), findsNothing);
      expect(find.text('Paid by bank transfer'), findsOneWidget);
      expect(find.text('Note added.'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      expect(find.byType(AppSelectableArea), findsOneWidget);
      final badge = tester.widget<Badge>(find.byType(Badge));
      expect(badge.isLabelVisible, isTrue);
      expect(
        find.descendant(of: find.byType(Badge), matching: find.text('1')),
        findsOneWidget,
      );
    });

    testWidgets('hides composer for read-only Library viewer', (tester) async {
      instance.documents = const [
        FakeDocument(42, title: 'Invoice', libraryId: 3),
      ];
      instance.noteRecords[42] = [_note(id: 1, canDelete: false)];
      await _openDocument(tester, instance);
      await _openNotes(tester);

      expect(find.text('Add note'), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Paid on 2 April by bank transfer'), findsOneWidget);
      expect(find.byTooltip('Delete note'), findsNothing);
    });

    testWidgets('hides composer and delete buttons without write scope', (
      tester,
    ) async {
      instance.keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'read'});
      instance.noteRecords[42] = [_note(id: 1, canDelete: true)];
      await _openDocument(tester, instance);
      await _openNotes(tester);

      expect(find.text('Add note'), findsNothing);
      expect(find.byTooltip('Delete note'), findsNothing);
      expect(find.text('Paid on 2 April by bank transfer'), findsOneWidget);
    });

    testWidgets('deletes a note after confirmation and respects canDelete', (
      tester,
    ) async {
      instance.noteRecords[42] = [
        _note(id: 1, text: 'Mine', author: 'Alice', canDelete: true),
        _note(id: 2, text: 'Others', author: 'Bob', canDelete: false),
      ];
      await _openDocument(tester, instance);
      await _openNotes(tester);

      expect(find.text('Mine'), findsOneWidget);
      expect(find.text('Others'), findsOneWidget);
      expect(find.byTooltip('Delete note'), findsOneWidget);

      await tester.tap(find.byTooltip('Delete note'));
      await tester.pumpAndSettle();
      expect(find.text('Delete note?'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Mine'), findsOneWidget);

      await tester.tap(find.byTooltip('Delete note'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();

      expect(find.text('Mine'), findsNothing);
      expect(find.text('Others'), findsOneWidget);
      expect(find.text('Note deleted.'), findsOneWidget);
    });

    testWidgets('a list that fails to load can be tried again', (tester) async {
      var fail = true;
      instance.failRequest = (request) =>
          fail && request.uri.path.endsWith('/notes') ? 500 : null;
      await _openDocument(tester, instance);
      await _openNotes(tester);

      expect(find.text('Could not load the notes'), findsOneWidget);
      fail = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();

      expect(find.text('No notes yet'), findsOneWidget);
    });

    testWidgets('says why adding a note failed', (tester) async {
      await _openDocument(tester, instance);
      await _openNotes(tester);
      instance.failRequest = (request) =>
          request.method == 'POST' && request.uri.path.endsWith('/notes')
          ? 500
          : null;

      await tester.enterText(find.byType(TextField), 'Will fail');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Add note'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Could not add the note'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Will fail',
      );
    });
  });
}
