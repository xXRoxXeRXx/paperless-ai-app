import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/widgets/app_card.dart';
import 'package:paperless_ai/core/widgets/app_thumbnail.dart';
import 'package:paperless_ai/features/documents/presentation/document_card.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_preference_store.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

Future<void> _openDocuments(
  WidgetTester tester,
  FakeInstance instance, {
  FakePreferenceStore? preferences,
  Locale locale = const Locale('en'),
}) async {
  await pumpTestApp(
    tester,
    locale: locale,
    instance: instance,
    preferences: preferences,
    store: FakeCredentialStore(_credentials),
  );
  await tester.tap(
    find.text(locale.languageCode == 'de' ? 'Dokumente' : 'Documents'),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('switches between list and grid and persists the choice', (
    tester,
  ) async {
    final preferences = FakePreferenceStore();
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(
          42,
          title: 'Invoice ACME 2026-10',
          created: '2026-10-03',
          correspondent: 3,
          tags: [5, 7],
        ),
      ];

    await _openDocuments(tester, instance, preferences: preferences);

    // Defaults to list view.
    expect(find.byType(DocumentCard), findsNothing);
    expect(find.byTooltip('Grid view'), findsOneWidget);

    // Switch to grid view.
    await tester.tap(find.byTooltip('Grid view'));
    await tester.pumpAndSettle();

    expect(find.byType(DocumentCard), findsOneWidget);
    expect(find.byTooltip('List view'), findsOneWidget);
    expect(await preferences.getString('documents_view_mode'), 'grid');

    // Card shows title and compact correspondent · date line, no tags.
    expect(find.text('Invoice ACME 2026-10'), findsOneWidget);
    expect(find.text('ACME Corp · Oct 3'), findsOneWidget);
    expect(find.text('Invoice · Tax'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(DocumentCard),
        matching: find.byType(AppThumbnail),
      ),
      findsOneWidget,
    );

    // Tapping a card opens the Document.
    await tester.tap(find.byType(DocumentCard));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Details'), findsOneWidget);
  });

  testWidgets('restores grid view on next start and hides the toggle in '
      'semantic search', (tester) async {
    final preferences = FakePreferenceStore()
      ..values['documents_view_mode'] = 'grid';
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(1, title: 'First'),
        FakeDocument(2, title: 'Second'),
      ];

    await _openDocuments(tester, instance, preferences: preferences);

    expect(find.byType(DocumentCard), findsNWidgets(2));
    expect(find.byTooltip('List view'), findsOneWidget);

    // Switching to semantic search hides the view toggle.
    await tester.tap(find.byTooltip('Search by meaning'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('List view'), findsNothing);
    expect(find.byTooltip('Grid view'), findsNothing);
  });

  testWidgets('uses 2 columns on a phone and highlights the selected card '
      'in wide split view', (tester) async {
    final preferences = FakePreferenceStore()
      ..values['documents_view_mode'] = 'grid';
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(1, title: 'First'),
        FakeDocument(2, title: 'Second'),
        FakeDocument(3, title: 'Third'),
      ];

    // Phone width -> 2 columns (First and Second share the top row).
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _openDocuments(tester, instance, preferences: preferences);

    final firstRect = tester.getRect(find.byType(DocumentCard).at(0));
    final secondRect = tester.getRect(find.byType(DocumentCard).at(1));
    final thirdRect = tester.getRect(find.byType(DocumentCard).at(2));
    expect(firstRect.top, closeTo(secondRect.top, 1));
    expect(secondRect.left, greaterThan(firstRect.right));
    expect(thirdRect.top, greaterThan(firstRect.bottom));

    // Wide screen -> split view with 360dp list pane (still 2 columns) and
    // selected card highlighted with primaryContainer.
    tester.view.physicalSize = const Size(1000, 800);
    await tester.pumpAndSettle();

    await tester.tap(find.text('First'));
    await tester.pumpAndSettle();

    final firstCard = tester.widget<AppCard>(
      find.descendant(
        of: find.byType(DocumentCard).at(0),
        matching: find.byType(AppCard),
      ),
    );
    final secondCard = tester.widget<AppCard>(
      find.descendant(
        of: find.byType(DocumentCard).at(1),
        matching: find.byType(AppCard),
      ),
    );
    expect(firstCard.selected, isTrue);
    expect(secondCard.selected, isFalse);
  });

  testWidgets('scrolling in grid view loads the next page', (tester) async {
    final preferences = FakePreferenceStore()
      ..values['documents_view_mode'] = 'grid';
    final instance = FakeInstance()
      ..documents = [for (var id = 1; id <= 30; id++) FakeDocument(id)];

    await _openDocuments(tester, instance, preferences: preferences);

    await tester.scrollUntilVisible(
      find.text('Document 30'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();

    expect(find.text('Document 30'), findsOneWidget);
  });
}
