import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/widgets/app_button_group.dart';
import 'package:paperless_ai/core/widgets/app_filter_sheet.dart';
import 'package:paperless_ai/core/widgets/app_search_field.dart';
import 'package:paperless_ai/core/widgets/app_segmented_list.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';
import '../../support/app_shell.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

Future<void> _openChat(WidgetTester tester, FakeInstance instance) async {
  await pumpTestApp(
    tester,
    locale: const Locale('en'),
    instance: instance,
    store: FakeCredentialStore(_credentials),
  );
  await openTab(tester, 'Chat');
}

Future<void> _openFilters(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Filters'));
  await tester.pumpAndSettle();
}

/// Shows the options of [category] through the sheet's button group.
Future<void> _category(WidgetTester tester, String category) async {
  await tester.tap(
    find.descendant(
      of: find.byType(AppButtonGroup<FilterCategory>),
      matching: find.text(category),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _closeFilters(WidgetTester tester) async {
  await tester.tap(find.text('Done'));
  await tester.pumpAndSettle();
}

/// Asks [question] and lets the whole (scripted) answer arrive.
Future<void> _ask(WidgetTester tester, String question) async {
  await tester.enterText(find.byType(TextField), question);
  await tester.testTextInput.receiveAction(TextInputAction.send);
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

/// The `filters` of the last `/api/rag/chat` request, or null without.
Object? _lastFilters(FakeInstance instance) {
  final body =
      instance.requests.lastWhere((r) => r.uri.path == '/api/rag/chat').data
          as Map<Object?, Object?>;
  return body['filters'];
}

/// Whether the segment holding [label] ends its group at the top and at
/// the bottom, where it gets the large corners.
(bool, bool) _ends(WidgetTester tester, String label) {
  final segment = tester.widget<AppListSegment>(
    find.ancestor(of: find.text(label), matching: find.byType(AppListSegment)),
  );
  return (segment.first, segment.last);
}

void main() {
  testWidgets('the sheet is titled, a button group picks whose values are '
      'listed and each group is a segmented list', (tester) async {
    final instance = FakeInstance()
      ..chatFilterCorrespondents = ['Allianz', 'City Power', 'Telekom']
      ..chatFilterDocumentTypes = ['Contract', 'Invoice'];
    await _openChat(tester, instance);

    await _openFilters(tester);

    expect(
      tester.getSemantics(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Filters'),
        ),
      ),
      isSemantics(isHeader: true, label: 'Filters'),
    );
    // The Instance cannot narrow a question by tags, so there is no Tags
    // button.
    final group = tester.widget<AppButtonGroup<FilterCategory>>(
      find.byType(AppButtonGroup<FilterCategory>),
    );
    expect(
      [for (final o in group.options) o.label],
      ['Correspondent', 'Document type', 'Date'],
    );
    expect(group.selected, FilterCategory.correspondent);
    expect(_ends(tester, 'Allianz'), (true, false));
    expect(_ends(tester, 'City Power'), (false, false));
    expect(_ends(tester, 'Telekom'), (false, true));
    expect(find.text('Contract'), findsNothing);
    expect(find.text('Created'), findsNothing);

    await _category(tester, 'Document type');
    expect(find.text('Allianz'), findsNothing);
    expect(_ends(tester, 'Contract'), (true, false));
    expect(_ends(tester, 'Invoice'), (false, true));

    await _category(tester, 'Date');
    expect(find.text('Contract'), findsNothing);
    expect(find.byType(AppSearchField), findsNothing);
    expect(_ends(tester, 'Created'), (true, true));
  });

  testWidgets('the search field narrows the listed values by name', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..chatFilterCorrespondents = ['Allianz', 'City Power', 'City Water'];
    await _openChat(tester, instance);
    await _openFilters(tester);

    expect(find.text('Search correspondents'), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byType(AppSearchField),
        matching: find.byType(TextField),
      ),
      'CITY',
    );
    await tester.pumpAndSettle();
    expect(find.text('Allianz'), findsNothing);
    expect(_ends(tester, 'City Power'), (true, false));
    expect(_ends(tester, 'City Water'), (false, true));

    await tester.enterText(
      find.descendant(
        of: find.byType(AppSearchField),
        matching: find.byType(TextField),
      ),
      'zzz',
    );
    await tester.pumpAndSettle();
    expect(find.text('No matching entries.'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('Allianz'), findsOneWidget);
    expect(find.text('City Water'), findsOneWidget);
  });

  testWidgets(
    'filters set before the chat show as chips and go with the question',
    (tester) async {
      final instance = FakeInstance();
      await _openChat(tester, instance);

      await _openFilters(tester);
      await tester.tap(find.text('City Water'));
      await tester.pumpAndSettle();
      await _category(tester, 'Document type');
      await tester.tap(find.text('Bill'));
      await tester.pumpAndSettle();
      await _closeFilters(tester);

      expect(find.text('From: City Water'), findsOneWidget);
      expect(find.text('Type: Bill'), findsOneWidget);

      await _ask(tester, 'What did I pay?');

      expect(_lastFilters(instance), {
        'correspondent': 'City Water',
        'documentType': 'Bill',
      });
    },
  );

  testWidgets('a filter set in a long chat shows just above the message '
      'field', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 700);
    addTearDown(tester.view.reset);
    final instance = FakeInstance();
    await _openChat(tester, instance);
    for (var i = 0; i < 8; i++) {
      await _ask(tester, 'Question $i');
    }
    // The conversation is longer than the screen: its start is out of view.
    expect(find.text('Question 0').hitTestable(), findsNothing);

    await _openFilters(tester);
    await tester.tap(find.text('City Water'));
    await tester.pumpAndSettle();
    await _closeFilters(tester);

    final chip = find.text('From: City Water').hitTestable();
    expect(chip, findsOneWidget);
    final field = tester.getRect(find.byType(TextField));
    expect(tester.getRect(chip).bottom, lessThanOrEqualTo(field.top));
    expect(tester.getRect(chip).bottom, greaterThan(field.top - 64));
  });

  testWidgets('only one correspondent can be picked at a time', (tester) async {
    final instance = FakeInstance();
    await _openChat(tester, instance);

    await _openFilters(tester);
    await tester.tap(find.text('City Water'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('City Power'));
    await tester.pumpAndSettle();
    await _closeFilters(tester);

    expect(find.text('From: City Power'), findsOneWidget);
    expect(find.text('From: City Water'), findsNothing);
  });

  testWidgets('a date range filter goes with the question', (tester) async {
    final instance = FakeInstance();
    await _openChat(tester, instance);

    await _openFilters(tester);
    await _category(tester, 'Date');
    await tester.tap(find.text('Created'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Switch to input'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Start Date'),
      '01/01/2026',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'End Date'),
      '03/31/2026',
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await _closeFilters(tester);

    expect(find.text('Created: Jan 1, 2026 – Mar 31, 2026'), findsOneWidget);
    await _ask(tester, 'q');
    expect(_lastFilters(instance), {'from': '2026-01-01', 'to': '2026-03-31'});
  });

  testWidgets('removing a chip during the chat drops that filter', (
    tester,
  ) async {
    final instance = FakeInstance();
    await _openChat(tester, instance);
    await _openFilters(tester);
    await tester.tap(find.text('City Water'));
    await tester.pumpAndSettle();
    await _category(tester, 'Document type');
    await tester.tap(find.text('Bill'));
    await tester.pumpAndSettle();
    await _closeFilters(tester);
    await _ask(tester, 'one');

    await tester.tap(find.byTooltip('Remove filter').first);
    await tester.pumpAndSettle();
    expect(find.text('From: City Water'), findsNothing);
    expect(find.text('Type: Bill'), findsOneWidget);
    await _ask(tester, 'two');

    expect(_lastFilters(instance), {'documentType': 'Bill'});
    expect(
      find.text('No Document mentions that.', findRichText: true),
      findsNWidgets(2),
    );
  });

  testWidgets('filter choices that fail to load can be retried', (
    tester,
  ) async {
    var fail = true;
    final instance = FakeInstance()
      ..failRequest = (r) =>
          fail && r.uri.path == '/api/rag/filters' ? 500 : null;
    await _openChat(tester, instance);

    await _openFilters(tester);
    expect(find.text('City Water'), findsNothing);
    expect(find.text('Try again'), findsOneWidget);

    // Date does not depend on the loaded filter options.
    await _category(tester, 'Date');
    expect(find.text('Created'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);

    await _category(tester, 'Correspondent');
    fail = false;
    await tester.ensureVisible(find.text('Try again'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('City Water'), findsOneWidget);
  });
}
