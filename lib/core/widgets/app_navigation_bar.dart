import 'package:material_ui/material_ui.dart';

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

/// Bottom navigation between top-level destinations. Feature code uses
/// this wrapper, never Material's [NavigationBar] directly.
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
  Widget build(BuildContext context) => NavigationBar(
    selectedIndex: selectedIndex,
    onDestinationSelected: onSelected,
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
  );
}
