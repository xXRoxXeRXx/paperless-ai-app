import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/widgets/app_menu_chip.dart';
import 'package:paperless_ai/core/widgets/app_search_field.dart';
import 'package:paperless_ai/core/widgets/app_segmented_list.dart';

import '../../support/app_shell.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

/// Starts connected to [instance] and opens the Document list.
Future<void> _openDocuments(WidgetTester tester, FakeInstance instance) async {
  await pumpTestApp(
    tester,
    locale: const Locale('en'),
    instance: instance,
    store: FakeCredentialStore(_credentials),
  );
  await tester.tap(find.text('Documents'));
  await tester.pumpAndSettle();
}

bool _isPage(RequestOptions request) =>
    request.uri.path == '/api/documents' &&
    request.uri.queryParameters['count'] != 'false';

/// Household (1) and Family (3) are the default Libraries of the fake.
FakeInstance _withTwoLibraries() => FakeInstance()
  ..documents = const [
    FakeDocument(1, title: 'Electricity bill', libraryId: 1),
    FakeDocument(2, title: 'School report', libraryId: 3),
  ];

void main() {
  testWidgets('browses all readable Libraries by default', (tester) async {
    final instance = _withTwoLibraries();

    await _openDocuments(tester, instance);

    expect(find.text('All libraries'), findsOneWidget);
    expect(find.text('Electricity bill'), findsOneWidget);
    expect(find.text('School report'), findsOneWidget);
    final page = instance.requests.where(_isPage).last;
    expect(page.uri.queryParameters.containsKey('library'), isFalse);
  });

  testWidgets('the Library chip has as much room below it as above it', (
    tester,
  ) async {
    await _openDocuments(tester, _withTwoLibraries());

    final search = tester.getRect(find.byType(AppSearchField));
    final chip = tester.getRect(find.byType(AppMenuChip<int?>));
    final firstRow = tester.getRect(find.byType(AppListSegment).first);
    expect(firstRow.top - chip.bottom, closeTo(chip.top - search.bottom, 1));
  });

  testWidgets('choosing a Library limits the list to it', (tester) async {
    final instance = _withTwoLibraries();
    await _openDocuments(tester, instance);

    await _chooseLibrary(tester, from: 'All libraries', to: 'Family');

    expect(find.text('School report'), findsOneWidget);
    expect(find.text('Electricity bill'), findsNothing);
    expect(
      instance.requests.where(_isPage).last.uri.queryParameters['library'],
      '3',
    );

    await _chooseLibrary(tester, from: 'Family', to: 'All libraries');

    expect(find.text('Electricity bill'), findsOneWidget);
    expect(find.text('School report'), findsOneWidget);
  });

  testWidgets('the keyword search stays within the chosen Library', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(1, title: 'Invoice power', libraryId: 1),
        FakeDocument(2, title: 'Invoice school trip', libraryId: 3),
      ];
    await _openDocuments(tester, instance);
    await _chooseLibrary(tester, from: 'All libraries', to: 'Household');

    await tester.enterText(find.byType(TextField), 'invoice');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(find.text('Invoice power'), findsOneWidget);
    expect(find.text('Invoice school trip'), findsNothing);
    final page = instance.requests.where(_isPage).last;
    expect(page.uri.queryParameters['q'], 'invoice');
    expect(page.uri.queryParameters['library'], '1');
  });

  testWidgets('Companion Mode shows no Library controls', (tester) async {
    final instance = FakeInstance()
      ..archiveMode = FakeArchiveMode.paperless
      ..documents = const [FakeDocument(1, title: 'Electricity bill')];

    await _openDocuments(tester, instance);

    expect(find.text('Electricity bill'), findsOneWidget);
    expect(find.text('All libraries'), findsNothing);
    expect(find.byTooltip('Library'), findsNothing);
    expect(
      instance.requests.where(_isPage).last.uri.queryParameters,
      isNot(contains('library')),
    );
  });

  testWidgets('a key limited to certain Libraries offers only those', (
    tester,
  ) async {
    final instance =
        FakeInstance(
            keys: {
              FakeInstance.validKey: const FakeApiKey(libraryIds: {3}),
            },
          )
          ..libraries = const [
            FakeLibrary(id: 1, name: 'Household', role: 'editor'),
            FakeLibrary(id: 3, name: 'Family', role: 'viewer'),
            FakeLibrary(id: 4, name: 'Office', role: 'owner'),
          ];
    await _openDocuments(tester, instance);

    await tester.tap(find.text('All libraries'));
    await tester.pumpAndSettle();

    expect(find.text('Family'), findsOneWidget);
    expect(find.text('Household'), findsNothing);
    expect(find.text('Office'), findsNothing);
  });

  testWidgets('disconnecting forgets the chosen Library', (tester) async {
    final instance = _withTwoLibraries();
    await _openDocuments(tester, instance);
    await _chooseLibrary(tester, from: 'All libraries', to: 'Family');

    await openTab(tester, 'Overview');
    await tester.tap(find.byTooltip('Accounts'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Sign out'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Connect to an Instance'));
    await tester.pumpAndSettle();
    await tester.enterText(_fieldLabeled('Instance URL'), FakeInstance.baseUrl);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.enterText(
      _fieldLabeled('Username'),
      FakeInstance.validUsername,
    );
    await tester.enterText(
      _fieldLabeled('Password'),
      FakeInstance.validPassword,
    );
    final signIn = find.widgetWithText(FilledButton, 'Sign in');
    await tester.ensureVisible(signIn);
    await tester.pumpAndSettle();
    await tester.tap(signIn);
    await tester.pumpAndSettle();

    await openTab(tester, 'Documents');

    expect(find.text('All libraries'), findsOneWidget);
    expect(find.text('Electricity bill'), findsOneWidget);
    expect(find.text('School report'), findsOneWidget);
    expect(
      instance.requests
          .where(_isPage)
          .last
          .uri
          .queryParameters
          .containsKey('library'),
      isFalse,
    );
  });
}

Finder _fieldLabeled(String label) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == label,
);

Future<void> _chooseLibrary(
  WidgetTester tester, {
  required String from,
  required String to,
}) async {
  await tester.tap(find.text(from));
  await tester.pumpAndSettle();
  await tester.tap(
    find.ancestor(of: find.text(to), matching: find.byType(MenuItemButton)),
  );
  await tester.pumpAndSettle();
}
