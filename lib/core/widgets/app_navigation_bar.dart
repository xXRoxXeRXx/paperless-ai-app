import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// One destination of an [AppNavigationBar].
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

/// Bottom navigation between top-level destinations: an Ink surface under
/// a 1px hairline, with a pill-shaped accent indicator behind the selected
/// destination (colours from the theme). Feature code uses this wrapper,
/// never Material's [NavigationBar] directly.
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
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(
        top: BorderSide(
          color: context.ink.border,
          width: AppSizeTokens.hairline,
        ),
      ),
    ),
    child: NavigationBar(
      selectedIndex: selectedIndex,
      onDestinationSelected: onSelected,
      animationDuration: context.tokens.motionMedium,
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
}
