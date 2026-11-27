import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/widgets/app_choice_list_item.dart';
import 'package:paperless_ai/core/widgets/app_list_item.dart';
import 'package:paperless_ai/core/widgets/app_switch_list_item.dart';
import 'package:paperless_ai/core/widgets/app_tonal_icon.dart';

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

  group('tonal leading icon', () {
    final scheme = ColorScheme.fromSeed(seedColor: Colors.indigo);

    Future<void> pump(WidgetTester tester, Widget item) => tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(colorScheme: scheme),
        home: Material(child: item),
      ),
    );

    /// The circle behind [icon]: its diameter and fill.
    (Size, Color?) circle(WidgetTester tester, IconData icon) {
      final box = find.ancestor(
        of: find.byIcon(icon),
        matching: find.byWidgetPredicate(
          (w) =>
              w is DecoratedBox &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).shape == BoxShape.circle,
        ),
      );
      final decoration =
          tester.widget<DecoratedBox>(box).decoration as BoxDecoration;
      return (tester.getSize(box), decoration.color);
    }

    testWidgets('sits in a 40dp circle of the tone\'s container colour', (
      tester,
    ) async {
      await pump(
        tester,
        const AppListItem(
          title: 'Disconnect',
          leadingIcon: Icons.link_off,
          leadingIconTone: AppIconTone.error,
        ),
      );

      final (size, fill) = circle(tester, Icons.link_off);
      expect(size, const Size.square(40));
      expect(fill, scheme.errorContainer);
      final icon = tester.widget<Icon>(find.byIcon(Icons.link_off));
      expect(icon.color, scheme.onErrorContainer);
      expect(
        tester.getSize(find.byIcon(Icons.link_off)),
        const Size.square(24),
      );
    });

    testWidgets('each tone uses its own container colours', (tester) async {
      final expected = {
        AppIconTone.primary: (
          scheme.primaryContainer,
          scheme.onPrimaryContainer,
        ),
        AppIconTone.secondary: (
          scheme.secondaryContainer,
          scheme.onSecondaryContainer,
        ),
        AppIconTone.tertiary: (
          scheme.tertiaryContainer,
          scheme.onTertiaryContainer,
        ),
      };
      for (final MapEntry(key: tone, value: (fill, ink)) in expected.entries) {
        await pump(
          tester,
          AppListItem(
            title: 'x',
            leadingIcon: Icons.tag,
            leadingIconTone: tone,
          ),
        );
        expect(circle(tester, Icons.tag).$2, fill);
        expect(tester.widget<Icon>(find.byIcon(Icons.tag)).color, ink);
      }
    });

    testWidgets('switch and choice rows take a tone too', (tester) async {
      await pump(
        tester,
        Column(
          children: [
            AppSwitchListItem(
              title: 'App lock',
              leadingIcon: Icons.lock_outline,
              leadingIconTone: AppIconTone.tertiary,
              value: false,
              onChanged: (_) {},
            ),
            AppChoiceListItem<int>(
              title: 'Limit',
              tooltip: 'Change',
              leadingIcon: Icons.data_usage,
              leadingIconTone: AppIconTone.secondary,
              choices: const [1, 2],
              label: (n) => '$n',
              value: 1,
              onSelected: (_) {},
            ),
          ],
        ),
      );

      expect(circle(tester, Icons.lock_outline).$2, scheme.tertiaryContainer);
      expect(circle(tester, Icons.data_usage).$2, scheme.secondaryContainer);
    });
  });

  testWidgets('a choice row opens a menu with its value selected and a '
      'value from an earlier version still pickable', (tester) async {
    int? chosen;
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: AppChoiceListItem<int>(
            title: 'Limit',
            tooltip: 'Change',
            choices: const [1, 2],
            label: (n) => '$n MB',
            value: 3,
            onSelected: (n) => chosen = n,
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Change'));
    await tester.pumpAndSettle();

    Finder item(String label) => find.ancestor(
      of: find.text(label),
      matching: find.byType(MenuItemButton),
    );
    expect(item('1 MB'), findsOneWidget);
    expect(item('2 MB'), findsOneWidget);
    expect(
      find.descendant(of: item('3 MB'), matching: find.byIcon(Icons.check)),
      findsOneWidget,
    );
    await tester.tap(item('2 MB'));
    await tester.pumpAndSettle();
    expect(chosen, 2);
  });
}
