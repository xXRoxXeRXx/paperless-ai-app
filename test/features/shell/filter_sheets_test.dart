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
List<String> _layout(WidgetTester tester) {
  final parts = {
    'title': _inSheet(find.text('Filters')),
    'categories': _inSheet(find.byType(AppButtonGroup<FilterCategory>)),
    'search': _inSheet(find.byType(AppSearchField)),
    'options': _inSheet(find.byType(AppCheckListItem)).first,
    'dates': _inSheet(find.text('Dates')),
    'created': _inSheet(find.text('Created')),
    'done': _inSheet(find.text('Done')),
  };
  final tops = {
    for (final MapEntry(:key, :value) in parts.entries)
      key: tester.getTopLeft(value).dy,
  };
  return parts.keys.toList()..sort((a, b) => tops[a]!.compareTo(tops[b]!));
}

void main() {
  testWidgets('the Documents and Archive Chat filter sheets are built the '
      'same way: categories, search, options, dates, Done', (tester) async {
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
    expect(_inSheet(find.byType(AppFilterSheet)), findsOneWidget);
    final documents = _layout(tester);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    await openTab(tester, 'Chat');
    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    expect(_inSheet(find.byType(AppFilterSheet)), findsOneWidget);
    final chat = _layout(tester);

    const order = [
      'title',
      'categories',
      'search',
      'options',
      'dates',
      'created',
      'done',
    ];
    expect(documents, order);
    expect(chat, order);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
  });
}
