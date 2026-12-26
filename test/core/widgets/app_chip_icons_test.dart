import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/widgets/app_action_chip.dart';
import 'package:paperless_ai/core/widgets/app_input_chip.dart';
import 'package:paperless_ai/core/widgets/app_menu_button.dart';
import 'package:paperless_ai/core/widgets/app_menu_chip.dart';

/// The colour the icon is painted in.
Color? _iconColor(WidgetTester tester, IconData icon) => tester
    .renderObject<RenderParagraph>(
      find.descendant(of: find.byIcon(icon), matching: find.byType(RichText)),
    )
    .text
    .style
    ?.color;

void main() {
  testWidgets('the icons of every chip are in the accent colour', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              AppActionChip(
                label: 'Bills',
                leading: const Icon(Icons.bookmark_outline),
                onPressed: () {},
              ),
              const AppActionChip(
                label: 'Disabled',
                leading: Icon(Icons.block),
                onPressed: null,
              ),
              AppInputChip(
                label: 'Tag: Tax',
                removeTooltip: 'Remove',
                onRemoved: () {},
              ),
              AppMenuChip<int>(
                icon: Icons.folder_outlined,
                tooltip: 'Library',
                options: const [
                  AppMenuOption(value: 0, label: 'All'),
                  AppMenuOption(value: 1, label: 'Company'),
                ],
                selected: 0,
                onSelected: (_) {},
              ),
            ],
          ),
        ),
      ),
    );

    final primary = Theme.of(tester.element(find.byType(Scaffold)))
        .colorScheme
        .primary;
    expect(_iconColor(tester, Icons.bookmark_outline), primary);
    expect(_iconColor(tester, Icons.close), primary);
    expect(_iconColor(tester, Icons.folder_outlined), primary);
    expect(_iconColor(tester, Icons.block), isNot(primary));
  });
}
