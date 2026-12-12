import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/widgets/app_button_group.dart';
import 'package:paperless_ai/core/widgets/app_check_list_item.dart';
import 'package:paperless_ai/core/widgets/app_filter_sheet.dart';
import 'package:paperless_ai/core/widgets/app_search_field.dart';

import '../../support/app_shell.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

Finder _inSheet(Finder finder) =>
    find.descendant(of: find.byType(BottomSheet), matching: finder);

/// The parts of the open filter sheet from top to bottom, by name, as they
/// are laid out.
List<String> _layout(WidgetTester tester, Map<String, Finder> parts) {
  final tops = {
    for (final MapEntry(:key, :value) in parts.entries)
      key: tester.getTopLeft(value).dy,
  };
  return parts.keys.toList()..sort((a, b) => tops[a]!.compareTo(tops[b]!));
}

Future<({List<String> options, List<String> dates})> _inspectSheet(
  WidgetTester tester,
) async {
  expect(_inSheet(find.byType(AppFilterSheet)), findsOneWidget);
  expect(_inSheet(find.text('Created')), findsNothing);
  final options = _layout(tester, {
    'title': _inSheet(find.text('Filters')),
    'categories': _inSheet(find.byType(AppButtonGroup<FilterCategory>)),
    'search': _inSheet(find.byType(AppSearchField)),
    'options': _inSheet(find.byType(AppCheckListItem)).first,
    'done': _inSheet(find.text('Done')),
  });

  final date = find.descendant(
    of: _inSheet(find.byType(AppButtonGroup<FilterCategory>)),
    matching: find.text('Date'),
  );
  // The test font's wide letters make the categories scroll sideways.
  await tester.ensureVisible(date);
  await tester.pumpAndSettle();
  await tester.tap(date);
  await tester.pumpAndSettle();
  expect(_inSheet(find.byType(AppSearchField)), findsNothing);
  expect(_inSheet(find.byType(AppCheckListItem)), findsNothing);
  final dates = _layout(tester, {
    'title': _inSheet(find.text('Filters')),
    'categories': _inSheet(find.byType(AppButtonGroup<FilterCategory>)),
    'created': _inSheet(find.text('Created')),
    'done': _inSheet(find.text('Done')),
  });
  return (options: options, dates: dates);
}

void main() {
  testWidgets('the Documents and Archive Chat filter sheets are built the '
      'same way: categories, search and options or date rows, Done', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: FakeInstance(),
      store: FakeCredentialStore(_credentials),
    );

    await openTab(tester, 'Documents');
    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    final documents = await _inspectSheet(tester);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    await openTab(tester, 'Chat');
    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    final chat = await _inspectSheet(tester);

    const optionsOrder = ['title', 'categories', 'search', 'options', 'done'];
    const datesOrder = ['title', 'categories', 'created', 'done'];
    expect(documents.options, optionsOrder);
    expect(documents.dates, datesOrder);
    expect(chat.options, optionsOrder);
    expect(chat.dates, datesOrder);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
  });
}
