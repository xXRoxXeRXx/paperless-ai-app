import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/theme/app_tokens.dart';
import 'package:paperless_ai/core/widgets/app_list_group.dart';
import 'package:paperless_ai/core/widgets/app_segmented_list.dart';

void main() {
  testWidgets('groups stack as segmented lists with space between them', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: Column(
            children: [
              AppListGroup(
                selectedIndex: 1,
                children: [
                  SizedBox(height: 56, child: Text('A')),
                  SizedBox(height: 56, child: Text('B')),
                ],
              ),
              AppListGroup(children: [SizedBox(height: 56, child: Text('C'))]),
            ],
          ),
        ),
      ),
    );

    final lists = tester.widgetList<AppSegmentedList>(
      find.byType(AppSegmentedList),
    );
    expect(lists.map((l) => l.selectedIndex), [1, null]);
    final firstGroupBottom = tester
        .getBottomLeft(find.byType(AppSegmentedList).first)
        .dy;
    final secondGroupTop = tester
        .getTopLeft(find.byType(AppSegmentedList).last)
        .dy;
    expect(secondGroupTop - firstGroupBottom, AppSpacingTokens.lg);
  });
}
