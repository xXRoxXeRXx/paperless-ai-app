import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_choice_list_item.dart';
import 'package:paperless_ai/core/widgets/app_list_item.dart';
import 'package:paperless_ai/core/widgets/app_switch_list_item.dart';
import 'package:paperless_ai/core/widgets/app_text_placeholder.dart';
import 'package:paperless_ai/core/widgets/app_tonal_icon.dart';

void main() {
  testWidgets('renders a plain leading icon', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Material(
          child: AppListItem(
            title: 'Created',
            leading: AppListLeading.icon(Icons.event),
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.event), findsOneWidget);
  });

  testWidgets('an overline or subtitle still loading shows a placeholder '
      'that screen readers skip', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      const MaterialApp(
        home: Material(
          child: AppListItem(
            title: 'Power bill',
            overlinePending: true,
            subtitlePending: true,
            isThreeLine: true,
          ),
        ),
      ),
    );

    expect(find.byType(AppTextPlaceholder), findsNWidgets(2));
    expect(find.text('Power bill'), findsOneWidget);
    expect(tester.getSemantics(find.byType(ListTile)).label, 'Power bill');
    expect(tester.widget<ListTile>(find.byType(ListTile)).isThreeLine, isTrue);
    semantics.dispose();
  });

  testWidgets('renders a custom leading widget', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Material(
          child: AppListItem(
            title: 'Invoice',
            leading: AppListLeading.widget(SizedBox(key: Key('thumbnail'))),
          ),
        ),
      ),
    );

    expect(find.byKey(const Key('thumbnail')), findsOneWidget);
  });

  testWidgets('an action sits at the end beside the trailing text', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Material(
          child: AppListItem(
            title: 'Rent due',
            trailing: AppListTrailing.text('Tomorrow'),
            action: SizedBox(key: Key('action'), width: 48, height: 48),
          ),
        ),
      ),
    );

    expect(find.text('Tomorrow'), findsOneWidget);
    final action = tester.getTopLeft(find.byKey(const Key('action')));
    expect(
      action.dx,
      greaterThan(tester.getTopRight(find.text('Tomorrow')).dx),
    );
  });

  for (final selected in [false, true]) {
    testWidgets('highlighted trailing text is set in Roboto Bold, in the '
        'colour for ${selected ? 'a selected' : 'an unselected'} item', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Material(
            child: AppListItem(
              title: 'Rent due',
              selected: selected,
              trailing: const AppListTrailing.text(
                'Tomorrow',
                highlighted: true,
              ),
            ),
          ),
        ),
      );

      final text = find.text('Tomorrow');
      final colors = Theme.of(tester.element(text)).colorScheme;
      final style = tester.widget<Text>(text).style!;
      expect(style.fontWeight, FontWeight.w700);
      expect(
        style.color,
        selected ? colors.onSecondaryContainer : colors.primary,
      );
    });
  }

  testWidgets('renders trailing icon, text, or widget', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Material(
          child: Column(
            children: [
              AppListItem(
                title: 'Settings',
                trailing: AppListTrailing.icon(Icons.chevron_right),
              ),
              AppListItem(
                title: 'Invoice',
                trailing: AppListTrailing.text('Today'),
              ),
              AppListItem(
                title: 'Upload',
                trailing: AppListTrailing.widget(SizedBox(key: Key('action'))),
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.chevron_right), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.byKey(const Key('action')), findsOneWidget);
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
          leading: AppListLeading.tonalIcon(
            Icons.link_off,
            tone: AppIconTone.error,
          ),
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
            leading: AppListLeading.tonalIcon(Icons.tag, tone: tone),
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

  testWidgets('tapping the choice row title opens the menu', (tester) async {
    int? chosen;
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: AppChoiceListItem<int>(
            title: 'Limit',
            tooltip: 'Change limit',
            choices: const [1, 2],
            label: (n) => '$n MB',
            value: 1,
            onSelected: (n) => chosen = n,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Limit'));
    await tester.pumpAndSettle();

    final option = find.ancestor(
      of: find.text('2 MB'),
      matching: find.byType(MenuItemButton),
    );
    expect(option, findsOneWidget);
    await tester.tap(option);
    await tester.pumpAndSettle();
    expect(chosen, 2);
  });

  testWidgets('a disabled choice row neither opens the menu nor changes '
      'the value', (tester) async {
    int? chosen;
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: AppChoiceListItem<int>(
            title: 'Limit',
            tooltip: 'Change limit',
            choices: const [1, 2],
            label: (n) => '$n MB',
            value: 1,
            enabled: false,
            onSelected: (n) => chosen = n,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Limit'));
    await tester.pumpAndSettle();

    expect(find.byType(MenuItemButton), findsNothing);
    expect(chosen, isNull);
  });

  testWidgets('screen readers hear a choice row as one button with its value', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: AppChoiceListItem<int>(
              title: 'Limit',
              tooltip: 'Change limit',
              choices: const [1, 2],
              label: (n) => '$n MB',
              value: 1,
              onSelected: (_) {},
            ),
          ),
        ),
      );

      expect(
        tester.getSemantics(find.bySemanticsLabel('Limit')),
        matchesSemantics(
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
          label: 'Limit',
          value: '1 MB',
          hint: 'Change limit',
        ),
      );
    } finally {
      semantics.dispose();
    }
  });
}
