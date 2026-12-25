import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/theme/app_tokens.dart';
import 'package:paperless_ai/core/widgets/app_navigation_rail.dart';

void main() {
  Widget wrap(Widget child) => MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(body: child),
  );

  testWidgets('renders M3 Expressive modal expanded rail tokens and items', (
    tester,
  ) async {
    var closed = 0;
    var tapped = '';

    await tester.pumpWidget(
      wrap(
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppModalNavigationRail(
            closeTooltip: 'Close navigation menu',
            semanticLabel: 'Navigation menu',
            onClose: () => closed++,
            destinations: [
              AppNavigationRailDestination(
                label: 'Trash',
                icon: Icons.delete_outline,
                selectedIcon: Icons.delete,
                selected: true,
                onSelected: () => tapped = 'trash',
              ),
              AppNavigationRailDestination(
                label: 'Settings',
                icon: Icons.settings_outlined,
                selectedIcon: Icons.settings,
                onSelected: () => tapped = 'settings',
              ),
            ],
          ),
        ),
      ),
    );

    final railSize = tester.getSize(find.byType(AppModalNavigationRail));
    expect(
      railSize.width,
      greaterThanOrEqualTo(AppNavigationRailTokens.minWidth),
    );
    expect(railSize.width, lessThanOrEqualTo(AppNavigationRailTokens.maxWidth));

    final colors = AppTheme.light().colorScheme;
    final container = tester.widget<Material>(
      find
          .descendant(
            of: find.byType(AppModalNavigationRail),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(container.color, colors.surfaceContainer);
    expect(container.elevation, AppNavigationRailTokens.modalElevation);

    // Selected item uses selectedIcon + secondary label, inactive uses icon + onSurfaceVariant.
    expect(find.byIcon(Icons.delete), findsOneWidget);
    expect(find.byIcon(Icons.settings_outlined), findsOneWidget);

    final selectedText = tester.widget<Text>(find.text('Trash'));
    expect(selectedText.style?.color, colors.secondary);

    final unselectedText = tester.widget<Text>(find.text('Settings'));
    expect(unselectedText.style?.color, colors.onSurfaceVariant);

    // The Material 3 state layer: 8% hovered, 10% focused or pressed.
    final ink = tester.widget<InkWell>(
      find.ancestor(of: find.text('Settings'), matching: find.byType(InkWell)),
    );
    final stateLayer = colors.onSecondaryContainer;
    expect(ink.hoverColor, stateLayer.withValues(alpha: 0.08));
    expect(ink.focusColor, stateLayer.withValues(alpha: 0.1));
    expect(ink.splashColor, stateLayer.withValues(alpha: 0.1));
    expect(ink.highlightColor, stateLayer.withValues(alpha: 0.1));

    await tester.tap(find.text('Settings'));
    expect(tapped, 'settings');

    await tester.tap(find.byTooltip('Close navigation menu'));
    expect(closed, 1);
  });

  testWidgets('uses 3/4 width on phone screens and renders optional header', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      wrap(
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppModalNavigationRail(
            header: const Text('Paperless-AI'),
            closeTooltip: 'Close navigation menu',
            semanticLabel: 'Navigation menu',
            onClose: () {},
            destinations: [
              AppNavigationRailDestination(
                label: 'Settings',
                icon: Icons.settings_outlined,
                onSelected: () {},
              ),
            ],
          ),
        ),
      ),
    );

    final railSize = tester.getSize(find.byType(AppModalNavigationRail));
    expect(railSize.width, 300.0);
    expect(find.text('Paperless-AI'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Paperless-AI')).dx,
      lessThan(tester.getTopLeft(find.byTooltip('Close navigation menu')).dx),
    );
  });
}
