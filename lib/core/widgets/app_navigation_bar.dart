import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// One destination of an [AppNavigationBar] or an `AppNavigationRail`.
class AppNavigationDestination {
  const AppNavigationDestination({
    required this.label,
    required this.icon,
    this.selectedIcon,
  });

  final String label;
  final IconData icon;
  final IconData? selectedIcon;
}

/// A painter, not laid out yet, for [label] as a navigation bar or rail
/// shows it, with what [Text] takes from the device's accessibility settings.
/// The caller disposes it.
TextPainter navigationLabelPainter(BuildContext context, String label) {
  final style = Theme.of(context).navigationBarTheme.labelTextStyle
      ?.resolve({WidgetState.selected})
      ?.copyWith(
        fontWeight: MediaQuery.boldTextOf(context) ? FontWeight.bold : null,
        height: MediaQuery.maybeLineHeightScaleFactorOverrideOf(context),
        letterSpacing: MediaQuery.maybeLetterSpacingOverrideOf(context),
        wordSpacing: MediaQuery.maybeWordSpacingOverrideOf(context),
      );
  return TextPainter(
    text: TextSpan(text: label, style: style),
    textDirection: Directionality.of(context),
    locale: Localizations.maybeLocaleOf(context),
    // As far as [NavigationBar] lets its labels grow.
    textScaler: MediaQuery.textScalerOf(context)
        .clamp(maxScaleFactor: AppNavigationBarTokens.maxLabelScale),
  );
}

/// Bottom navigation between top-level destinations: a Material 3 navigation
/// bar (`AppNavigationBarTokens`) with a pill-shaped accent indicator behind
/// the selected destination (look from the theme). It is 64dp high and grows
/// where a label needs more than one line, such as a long translation at a
/// large text size. Feature code uses this wrapper, never Material's
/// [NavigationBar] directly.
class AppNavigationBar extends StatelessWidget {
  const AppNavigationBar({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<AppNavigationDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => NavigationBar(
      height: _height(context, constraints.maxWidth),
      selectedIndex: selectedIndex,
      onDestinationSelected: onSelected,
      animationDuration: AppMotionTokens.medium,
      destinations: [
        for (final destination in destinations)
          NavigationDestination(
            icon: Icon(destination.icon),
            selectedIcon: destination.selectedIcon == null
                ? null
                : Icon(destination.selectedIcon),
            label: destination.label,
          ),
      ],
    ),
  );

  /// The height at which every label shows whole, at least the token's.
  /// [NavigationBar] itself has a fixed height and lets labels run out of it.
  double _height(BuildContext context, double width) {
    final insets = MediaQuery.paddingOf(context);
    final labelWidth = (width - insets.horizontal) / destinations.length;
    var labelHeight = 0.0;
    for (final destination in destinations) {
      final painter = navigationLabelPainter(context, destination.label)
        ..layout(maxWidth: math.max(0, labelWidth));
      labelHeight = math.max(labelHeight, painter.height);
      painter.dispose();
    }
    return math.max(
      AppNavigationBarTokens.height,
      AppNavigationBarTokens.indicatorHeight +
          AppNavigationBarTokens.iconLabelGap +
          labelHeight +
          2 * AppNavigationBarTokens.verticalPadding,
    );
  }
}
