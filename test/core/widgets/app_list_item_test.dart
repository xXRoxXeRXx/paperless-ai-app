import 'package:flutter/material.dart';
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
}
