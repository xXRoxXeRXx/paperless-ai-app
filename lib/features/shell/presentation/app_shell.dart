import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_navigation_bar.dart';
import '../../../core/widgets/app_navigation_rail.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../documents/presentation/document_selection.dart';

/// Exposes [AppShell]'s modal expanded navigation rail to descendant tabs.
///
/// Each top-level tab owns its own inner [Scaffold], so tabs use
/// [AppShellMenu.maybeOpen] (or [AppShellMenuButton]) instead of
/// `Scaffold.of(context).openDrawer()`.
class AppShellMenu extends InheritedWidget {
  const AppShellMenu({super.key, required this.open, required super.child});

  final VoidCallback open;

  /// Returns a callback that opens the shell's modal navigation rail, or
  /// `null` when rendered outside [AppShell] (for example in isolated tests).
  static VoidCallback? maybeOpen(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppShellMenu>()?.open;

  @override
  bool updateShouldNotify(AppShellMenu oldWidget) => open != oldWidget.open;
}

/// Standard menu button that opens the [AppShell]'s modal expanded navigation
/// rail. Returns null-safe nothing when used outside [AppShell].
class AppShellMenuButton extends StatelessWidget {
  const AppShellMenuButton({super.key});

  @override
  Widget build(BuildContext context) {
    final open = AppShellMenu.maybeOpen(context);
    if (open == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    return AppIconButton(
      icon: Icons.menu,
      tooltip: l10n.navMenuOpen,
      onPressed: open,
    );
  }
}

/// The connected App Shell: the four top-level tabs (Overview, Documents,
/// Chat, Calendar) behind a bottom navigation bar, plus a Material 3
/// Expressive modal expanded navigation rail ([AppModalNavigationRail]) for
/// secondary destinations. Each tab keeps its own navigation stack and scroll
/// position while another one is shown.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.navigationShell});

  /// The tabs, built by the router's `StatefulShellRoute`.
  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  void _openMenu() => _scaffoldKey.currentState?.openDrawer();

  void _closeMenu() => _scaffoldKey.currentState?.closeDrawer();

  void _openSettings() {
    _closeMenu();
    context.push(AppRoutes.settings);
  }

  void _openMetadata() {
    _closeMenu();
    context.push(AppRoutes.metadata);
  }

  void _openTrash() {
    _closeMenu();
    context.push(AppRoutes.trash);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final showMetadata = ref.watch(
      capabilitiesProvider.select((c) => c.value?.canRead ?? false),
    );
    final showTrash = ref.watch(
      capabilitiesProvider.select((c) => c.value?.trash.isAvailable ?? false),
    );
    // Let a Document opened in the Documents tab keep the leading-edge back
    // swipe gesture (iOS) instead of opening the modal rail over it.
    final hasOpenDocument =
        widget.navigationShell.currentIndex == 1 &&
        ref.watch(documentSelectionProvider) != null;
    return AppShellMenu(
      open: _openMenu,
      child: Scaffold(
        key: _scaffoldKey,
        drawerEnableOpenDragGesture: !hasOpenDocument,
        drawerScrimColor: colors.scrim.withValues(
          alpha: AppNavigationRailTokens.scrimOpacity,
        ),
        drawer: AppModalNavigationRail(
          closeTooltip: l10n.navMenuClose,
          semanticLabel: l10n.navMenuLabel,
          onClose: _closeMenu,
          destinations: [
            if (showMetadata)
              AppNavigationRailDestination(
                label: l10n.metadataTitle,
                icon: Icons.label_outlined,
                selectedIcon: Icons.label,
                onSelected: _openMetadata,
              ),
            if (showTrash)
              AppNavigationRailDestination(
                label: l10n.trashTitle,
                icon: Icons.delete_outline,
                selectedIcon: Icons.delete,
                onSelected: _openTrash,
              ),
            AppNavigationRailDestination(
              label: l10n.settingsTitle,
              icon: Icons.settings_outlined,
              selectedIcon: Icons.settings,
              onSelected: _openSettings,
            ),
          ],
        ),
        body: widget.navigationShell,
        bottomNavigationBar: AppNavigationBar(
          selectedIndex: widget.navigationShell.currentIndex,
          // Tapping the shown tab again returns it to its first page.
          onSelected: (index) => widget.navigationShell.goBranch(
            index,
            initialLocation: index == widget.navigationShell.currentIndex,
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
      ),
    );
  }
}
