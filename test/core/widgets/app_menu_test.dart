import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_menu_button.dart';
import 'package:paperless_ai/core/widgets/app_menu_chip.dart';

// Expected values are the Material 3 Expressive menu spec as the Jetpack
// Compose Material 3 tokens give it (StandardMenuTokens and
// SegmentedMenuTokens 24.1.2, MenuDefaults): a 16dp container on
// surfaceContainerLow at elevation level 2 (3dp), 44dp items inset 4dp
// with 12dp padding, labelLarge labels, 20dp leading icons, and the
// selected item on tertiaryContainer with 12dp corners.

final _theme = AppTheme.light();
final _colors = _theme.colorScheme;

Future<void> _pump(WidgetTester tester, Widget menu) => tester.pumpWidget(
  MaterialApp(
    theme: _theme,
    home: Scaffold(
      appBar: AppBar(actions: [menu]),
      body: const SizedBox.shrink(),
    ),
  ),
);

Future<void> _open(WidgetTester tester, String tooltip) async {
  await tester.tap(find.byTooltip(tooltip));
  await tester.pumpAndSettle();
}

Finder _item(String label) =>
    find.ancestor(of: find.text(label), matching: find.byType(MenuItemButton));

/// The surface the menu's items lie on.
Material _panel(WidgetTester tester, String label) => tester
    .widgetList<Material>(
      find.ancestor(of: _item(label), matching: find.byType(Material)),
    )
    .first;

/// The surface of one item.
Material _itemSurface(WidgetTester tester, String label) => tester
    .widgetList<Material>(
      find.descendant(of: _item(label), matching: find.byType(Material)),
    )
    .first;

double _radius(ShapeBorder? shape) =>
    ((shape! as RoundedRectangleBorder).borderRadius as BorderRadius).topLeft.x;

TextStyle _labelStyle(WidgetTester tester, String label) =>
    DefaultTextStyle.of(tester.element(find.text(label))).style;

Widget _actions({bool enabled = true}) => AppActionMenuButton<String>(
  tooltip: 'More',
  enabled: enabled,
  options: const [
    AppMenuOption(value: 'share', label: 'Share', icon: Icons.share_outlined),
    AppMenuOption(value: 'open', label: 'Open', icon: Icons.open_in_new),
  ],
  onSelected: (_) {},
);

Widget _choices({int selected = 2, ValueChanged<int>? onSelected}) =>
    AppMenuButton<int>(
      icon: Icons.sort,
      tooltip: 'Sort',
      options: const [
        AppMenuOption(value: 1, label: 'One'),
        AppMenuOption(value: 2, label: 'Two'),
      ],
      selected: selected,
      onSelected: onSelected ?? (_) {},
    );

void main() {
  testWidgets('the menu is a 16dp surfaceContainerLow container at elevation '
      '3dp, without an outline', (tester) async {
    await _pump(tester, _actions());
    await _open(tester, 'More');

    final panel = _panel(tester, 'Share');
    expect(panel.color, _colors.surfaceContainerLow);
    expect(panel.elevation, 3);
    expect(_radius(panel.shape), 16);
    expect((panel.shape! as RoundedRectangleBorder).side, BorderSide.none);
  });

  testWidgets('items are 44dp high in a 48dp touch target, inset 4dp, with '
      '12dp padding, 4dp corners and 2dp above the first', (tester) async {
    await _pump(tester, _actions());
    await _open(tester, 'More');

    final panelRect = tester.getRect(
      find.ancestor(of: _item('Share'), matching: find.byType(Material)).first,
    );
    final itemRect = tester.getRect(
      find
          .descendant(of: _item('Share'), matching: find.byType(Material))
          .first,
    );
    expect(itemRect.height, 44);
    expect(tester.getSize(_item('Share')).height, 48);
    expect(itemRect.left - panelRect.left, 4);
    expect(panelRect.right - itemRect.right, 4);
    // 2dp of the menu's padding plus 2dp of the touch target around the
    // 44dp item.
    expect(itemRect.top - panelRect.top, 4);
    expect(itemRect.width, inInclusiveRange(112, 280));
    expect(
      tester.getRect(find.byIcon(Icons.share_outlined)).left - itemRect.left,
      12,
    );
    expect(_radius(_itemSurface(tester, 'Share').shape), 4);
    expect(_itemSurface(tester, 'Share').color, Colors.transparent);
  });

  testWidgets('labels are labelLarge in onSurface after a 20dp leading icon '
      'in onSurfaceVariant, 8dp apart', (tester) async {
    await _pump(tester, _actions());
    await _open(tester, 'More');

    final labelLarge = Theme.of(tester.element(find.text('Share')))
        .textTheme
        .labelLarge!;
    final style = _labelStyle(tester, 'Share');
    expect(style.fontSize, labelLarge.fontSize);
    expect(style.fontWeight, labelLarge.fontWeight);
    expect(style.color, _colors.onSurface);

    final icon = find.byIcon(Icons.share_outlined);
    expect(tester.getSize(icon), const Size.square(20));
    expect(IconTheme.of(tester.element(icon)).color, _colors.onSurfaceVariant);
    expect(
      tester.getRect(find.text('Share')).left - tester.getRect(icon).right,
      8,
    );
  });

  testWidgets('a long label ends in an ellipsis within the 280dp item', (
    tester,
  ) async {
    await _pump(
      tester,
      AppMenuButton<int>(
        icon: Icons.sort,
        tooltip: 'Sort',
        options: [AppMenuOption(value: 1, label: 'Long ' * 40)],
        selected: 1,
        onSelected: (_) {},
      ),
    );
    await _open(tester, 'Sort');

    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(MenuItemButton)).width, 280);
  });

  testWidgets('the chosen option of a choice menu is selected: a check, on '
      'tertiaryContainer with 12dp corners, announced as checked', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, _choices(selected: 2));
    await _open(tester, 'Sort');

    final chosen = _itemSurface(tester, 'Two');
    expect(chosen.color, _colors.tertiaryContainer);
    expect(_radius(chosen.shape), 12);
    expect(_labelStyle(tester, 'Two').color, _colors.onTertiaryContainer);
    final check = find.descendant(
      of: _item('Two'),
      matching: find.byIcon(Icons.check),
    );
    expect(check, findsOneWidget);
    expect(
      IconTheme.of(tester.element(check)).color,
      _colors.onTertiaryContainer,
    );

    final other = _itemSurface(tester, 'One');
    expect(other.color, Colors.transparent);
    expect(_radius(other.shape), 4);
    expect(_labelStyle(tester, 'One').color, _colors.onSurface);
    expect(
      find.descendant(of: _item('One'), matching: find.byIcon(Icons.check)),
      findsNothing,
    );

    expect(
      tester.getSemantics(_item('Two')),
      isSemantics(
        label: 'Two',
        hasTapAction: true,
        hasCheckedState: true,
        isChecked: true,
        isInMutuallyExclusiveGroup: true,
      ),
    );
    expect(
      tester.getSemantics(_item('One')),
      isSemantics(
        label: 'One',
        hasTapAction: true,
        hasCheckedState: true,
        isChecked: false,
        isInMutuallyExclusiveGroup: true,
      ),
    );
    semantics.dispose();
  });

  testWidgets('choosing an option reports it and closes the menu', (
    tester,
  ) async {
    int? chosen;
    await _pump(tester, _choices(selected: 2, onSelected: (v) => chosen = v));
    await _open(tester, 'Sort');
    await tester.tap(_item('One'));
    await tester.pumpAndSettle();

    expect(chosen, 1);
    expect(find.byType(MenuItemButton), findsNothing);
  });

  testWidgets('the keyboard opens the menu and moves through its items', (
    tester,
  ) async {
    String? chosen;
    await _pump(
      tester,
      AppActionMenuButton<String>(
        tooltip: 'More',
        options: const [
          AppMenuOption(value: 'share', label: 'Share'),
          AppMenuOption(value: 'open', label: 'Open'),
        ],
        onSelected: (v) => chosen = v,
      ),
    );
    Focus.of(tester.element(find.byIcon(Icons.more_vert))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(_item('Share'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(chosen, 'open');
  });

  testWidgets('a disabled action menu button does not open', (tester) async {
    await _pump(tester, _actions(enabled: false));
    await tester.tap(find.byTooltip('More'), warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(find.byType(MenuItemButton), findsNothing);
  });

  testWidgets('the menu chip opens the same menu with the chosen option '
      'selected, null included', (tester) async {
    int? chosen = -1;
    await tester.pumpWidget(
      MaterialApp(
        theme: _theme,
        home: Scaffold(
          body: AppMenuChip<int?>(
            icon: Icons.folder_copy_outlined,
            tooltip: 'Library',
            options: const [
              AppMenuOption(value: null, label: 'All'),
              AppMenuOption(value: 1, label: 'Family'),
            ],
            selected: null,
            onSelected: (v) => chosen = v,
          ),
        ),
      ),
    );
    await _open(tester, 'Library');

    expect(_panel(tester, 'Family').color, _colors.surfaceContainerLow);
    expect(_itemSurface(tester, 'All').color, _colors.tertiaryContainer);
    await tester.tap(_item('Family'));
    await tester.pumpAndSettle();
    expect(chosen, 1);

    await _open(tester, 'Library');
    await tester.tap(_item('All'));
    await tester.pumpAndSettle();
    expect(chosen, isNull);
  });

  testWidgets('AppMenuChip rejects an empty options list', (tester) async {
    expect(
      () => AppMenuChip<int?>(
        icon: Icons.folder_copy_outlined,
        tooltip: 'Library',
        options: const [],
        selected: null,
        onSelected: (_) {},
      ),
      throwsAssertionError,
    );
  });

  testWidgets('dark mode uses the dark colour roles', (tester) async {
    final dark = AppTheme.dark();
    await tester.pumpWidget(
      MaterialApp(
        theme: dark,
        home: Scaffold(appBar: AppBar(actions: [_choices()])),
      ),
    );
    await _open(tester, 'Sort');

    expect(_panel(tester, 'One').color, dark.colorScheme.surfaceContainerLow);
    expect(
      _itemSurface(tester, 'Two').color,
      dark.colorScheme.tertiaryContainer,
    );
  });
}
