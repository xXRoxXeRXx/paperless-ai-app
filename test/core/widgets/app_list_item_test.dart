import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/widgets/app_list_item.dart';

void main() {
  testWidgets('the leading icon can carry its own color', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Material(
          child: AppListItem(
            title: 'Upload',
            leadingIcon: Icons.block,
            leadingIconColor: Colors.red,
          ),
        ),
      ),
    );

    expect(tester.widget<Icon>(find.byIcon(Icons.block)).color, Colors.red);
  });

  testWidgets('a list item without inset lines up with the content', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Material(child: AppListItem(title: 'Instance', inset: false)),
      ),
    );

    expect(tester.getTopLeft(find.text('Instance')).dx, 0);
  });

  testWidgets('a leading widget takes the place of the icon', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Material(
          child: AppListItem(
            title: 'Invoice',
            leadingIcon: Icons.block,
            leading: SizedBox(key: Key('thumbnail')),
          ),
        ),
      ),
    );

    expect(find.byKey(const Key('thumbnail')), findsOneWidget);
    expect(find.byIcon(Icons.block), findsNothing);
  });
}
