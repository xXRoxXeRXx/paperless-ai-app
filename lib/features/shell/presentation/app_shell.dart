import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/app_navigation_bar.dart';
import '../../../l10n/generated/app_localizations.dart';

/// The connected App Shell: the four top-level tabs (Overview, Documents,
/// Chat, Calendar) behind a bottom navigation bar. Each tab keeps its own
/// navigation stack and scroll position while another one is shown.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  /// The tabs, built by the router's `StatefulShellRoute`.
  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: AppNavigationBar(
        selectedIndex: navigationShell.currentIndex,
        // Tapping the shown tab again returns it to its first page.
        onSelected: (index) => navigationShell.goBranch(
          index,
          initialLocation: index == navigationShell.currentIndex,
        ),
        destinations: [
          AppNavigationDestination(
            label: l10n.navOverview,
            icon: Icons.space_dashboard_outlined,
            selectedIcon: Icons.space_dashboard,
          ),
          AppNavigationDestination(
            label: l10n.navDocuments,
            icon: Icons.description_outlined,
            selectedIcon: Icons.description,
          ),
          AppNavigationDestination(
            label: l10n.navChat,
            icon: Icons.forum_outlined,
            selectedIcon: Icons.forum,
          ),
          AppNavigationDestination(
            label: l10n.navCalendar,
            icon: Icons.calendar_month_outlined,
            selectedIcon: Icons.calendar_month,
          ),
        ],
      ),
    );
  }
}
