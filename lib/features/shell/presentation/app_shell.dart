import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_brand.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_navigation_bar.dart';
import '../../../core/widgets/app_navigation_rail.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../documents/presentation/document_selection.dart';
import '../../upload/presentation/upload_controller.dart';

/// Exposes [AppShell]'s modal expanded navigation rail to descendant tabs,
/// along with whether the menu button should display an upload status dot.
///
/// Each top-level tab owns its own inner [Scaffold], so tabs use
/// [AppShellMenu.maybeOpen] (or [AppShellMenuButton]) instead of
/// `Scaffold.of(context).openDrawer()`.
class AppShellMenu extends InheritedWidget {
  const AppShellMenu({
    super.key,
    required this.open,
    this.showStatusDot = false,
    this.statusIsError = false,
    required super.child,
  });

  final VoidCallback open;
  final bool showStatusDot;
  final bool statusIsError;

  /// Returns a callback that opens the shell's modal navigation rail, or
  /// `null` when rendered outside [AppShell] (for example in isolated tests).
  static VoidCallback? maybeOpen(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppShellMenu>()?.open;

  static AppShellMenu? _maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppShellMenu>();

  @override
  bool updateShouldNotify(AppShellMenu oldWidget) =>
      open != oldWidget.open ||
      showStatusDot != oldWidget.showStatusDot ||
      statusIsError != oldWidget.statusIsError;
}

/// Standard menu button that opens the [AppShell]'s modal expanded navigation
/// rail. Displays a subtle status dot when uploads are active or failed.
/// Returns null-safe nothing when used outside [AppShell].
class AppShellMenuButton extends StatelessWidget {
  const AppShellMenuButton({super.key});

  @override
  Widget build(BuildContext context) {
    final menu = AppShellMenu._maybeOf(context);
    if (menu == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final button = AppIconButton(
      icon: Icons.menu,
      tooltip: l10n.navMenuOpen,
      onPressed: menu.open,
    );
    if (!menu.showStatusDot) return button;
    final statusLabel = menu.statusIsError
        ? l10n.navMenuOpenUploadsFailed
        : l10n.navMenuOpenUploadsRunning;
    return Semantics(
      container: true,
      button: true,
      label: statusLabel,
      onTap: menu.open,
      excludeSemantics: true,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          button,
          PositionedDirectional(
            top: AppNavigationRailTokens.menuStatusDotInset,
            end: AppNavigationRailTokens.menuStatusDotInset,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: Container(
                  key: const Key('appShellMenuStatusDot'),
                  width: AppNavigationRailTokens.menuStatusDotSize,
                  height: AppNavigationRailTokens.menuStatusDotSize,
                  decoration: BoxDecoration(
                    color: menu.statusIsError ? colors.error : colors.primary,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The tabs the navigation bar shows, in order.
///
/// On Paperless-AI: Overview, Documents, Chat and Calendar, whatever the
/// Capabilities say; a tab whose function is switched off or not permitted
/// stays and explains why. Metadata and Share links are in the navigation
/// menu.
///
/// On Paperless-ngx: Overview, Documents, Metadata and Share links. AI is
/// optional there and mostly off, so Chat shows only once the Capabilities
/// allowed it ([Account.hasChat], which a failed detection leaves as it is):
/// it takes the last place, no other tab moves, and Share links
/// goes to the navigation menu.
final shownShellTabsProvider = Provider<List<ShellTab>>((ref) {
  final type =
      ref.watch(connectedCredentialsProvider.select((c) => c?.instanceType)) ??
      InstanceType.paperlessAi;
  if (type == InstanceType.paperlessAi) {
    return const [
      ShellTab.overview,
      ShellTab.documents,
      ShellTab.chat,
      ShellTab.calendar,
    ];
  }
  final hasChat = ref.watch(
    connectionControllerProvider.select(
      (c) => switch (c.value) {
        Connected(:final account) => account.hasChat,
        _ => false,
      },
    ),
  );
  return [
    ShellTab.overview,
    ShellTab.documents,
    ShellTab.metadata,
    hasChat ? ShellTab.chat : ShellTab.shareLinks,
  ];
});

/// The connected App Shell: the top-level tabs (see [shownShellTabsProvider])
/// behind a bottom navigation bar, plus a Material 3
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

  void _openUploads() {
    _closeMenu();
    context.push(AppRoutes.upload);
  }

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

  /// The tab last shown, and for which Account.
  (String, ShellTab)? _lastShown;

  /// [tabs], but with the tab the user is on when it just lost its place to
  /// another one (Chat and Share links on Paperless-ngx, once the
  /// Capabilities are detected): it stays until the user leaves it.
  List<ShellTab> _keepingCurrent(
    List<ShellTab> tabs,
    ShellTab current,
    String accountId,
  ) {
    if (tabs.contains(current)) {
      _lastShown = (accountId, current);
      return tabs;
    }
    return _lastShown == (accountId, current)
        ? [...tabs.take(tabs.length - 1), current]
        : tabs;
  }

  bool _leavingHiddenTab = false;

  /// Leaves a tab that is no longer shown, such as Calendar after switching
  /// to a Paperless-ngx Account, for the Overview.
  void _showOverviewInstead() {
    if (_leavingHiddenTab) return;
    _leavingHiddenTab = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _leavingHiddenTab = false;
      if (!mounted) return;
      final current = ShellTab.at(widget.navigationShell.currentIndex);
      if (ref.read(shownShellTabsProvider).contains(current)) return;
      widget.navigationShell.goBranch(ShellTab.overview.index);
    });
  }

  void _openShareLinks() {
    _closeMenu();
    context.push(AppRoutes.shareLinks);
  }

  /// System back on a tab other than the Overview: the tabs keep no history
  /// between them, so back leads to the Overview rather than out of the app.
  /// The tab left keeps its state. Back inside a tab (an open Document,
  /// multiselect) is handled there first; an open navigation menu closes
  /// before the tab is left.
  void _backToOverview() {
    if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
      _closeMenu();
      return;
    }
    widget.navigationShell.goBranch(ShellTab.overview.index);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final canUpload = ref.watch(
      capabilitiesProvider.select(
        (c) => c.current?.upload.isAvailable ?? false,
      ),
    );
    final showMetadata = ref.watch(
      capabilitiesProvider.select((c) => c.current?.canRead ?? false),
    );
    final showTrash = ref.watch(
      capabilitiesProvider.select((c) => c.current?.trash.isAvailable ?? false),
    );
    final showShareLinks = ref.watch(
      capabilitiesProvider.select(
        (c) => c.current?.shareLinksOverview ?? false,
      ),
    );
    // Watching uploadControllerProvider here also ensures persisted uploads
    // restore and resume automatically as soon as the connected shell mounts.
    final uploadBadge = ref.watch(
      uploadControllerProvider.select(
        (q) => (
          count: q.badgeCount,
          hasError: q.hasError,
          hasItems: q.items.isNotEmpty,
        ),
      ),
    );
    final showUploads = canUpload || uploadBadge.hasItems;
    final currentTab = ShellTab.at(widget.navigationShell.currentIndex);
    final tabs = _keepingCurrent(
      ref.watch(shownShellTabsProvider),
      currentTab,
      ref.watch(activeAccountIdProvider),
    );
    // As tabs they leave the navigation menu.
    final metadataInMenu = showMetadata && !tabs.contains(ShellTab.metadata);
    final shareLinksInMenu =
        showShareLinks && !tabs.contains(ShellTab.shareLinks);
    if (!tabs.contains(currentTab)) _showOverviewInstead();
    // Let a Document opened in the Documents tab keep the leading-edge back
    // swipe gesture (iOS) instead of opening the modal rail over it.
    final hasOpenDocument =
        ShellTab.at(widget.navigationShell.currentIndex) ==
            ShellTab.documents &&
        ref.watch(documentSelectionProvider) != null;
    return AppShellMenu(
      open: _openMenu,
      showStatusDot: uploadBadge.count > 0,
      statusIsError: uploadBadge.hasError,
      child: PopScope(
        canPop: currentTab == ShellTab.overview,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _backToOverview();
        },
        child: Scaffold(
          key: _scaffoldKey,
          drawerEnableOpenDragGesture: !hasOpenDocument,
          drawerScrimColor: colors.scrim.withValues(
            alpha: AppNavigationRailTokens.scrimOpacity,
          ),
          drawer: AppModalNavigationRail(
            header: const AppWordmark(),
            closeTooltip: l10n.navMenuClose,
            semanticLabel: l10n.navMenuLabel,
            onClose: _closeMenu,
            destinations: [
              if (showUploads)
                AppNavigationRailDestination(
                  label: l10n.uploadTitle,
                  icon: Icons.cloud_upload_outlined,
                  selectedIcon: Icons.cloud_upload,
                  badgeCount: uploadBadge.count,
                  badgeIsError: uploadBadge.hasError,
                  onSelected: _openUploads,
                ),
              if (metadataInMenu)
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
              if (shareLinksInMenu)
                AppNavigationRailDestination(
                  label: l10n.shareLinks,
                  icon: Icons.link,
                  selectedIcon: Icons.link,
                  onSelected: _openShareLinks,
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
            selectedIndex: tabs.contains(currentTab)
                ? tabs.indexOf(currentTab)
                : 0,
            // Tapping the shown tab again returns it to its first page.
            onSelected: (index) => widget.navigationShell.goBranch(
              tabs[index].index,
              initialLocation: tabs[index] == currentTab,
            ),
            destinations: [
              for (final tab in tabs)
                switch (tab) {
                  ShellTab.overview => AppNavigationDestination(
                    label: l10n.navOverview,
                    icon: Icons.space_dashboard_outlined,
                    selectedIcon: Icons.space_dashboard,
                  ),
                  ShellTab.documents => AppNavigationDestination(
                    label: l10n.navDocuments,
                    icon: Icons.description_outlined,
                    selectedIcon: Icons.description,
                  ),
                  ShellTab.chat => AppNavigationDestination(
                    label: l10n.navChat,
                    icon: Icons.forum_outlined,
                    selectedIcon: Icons.forum,
                  ),
                  ShellTab.calendar => AppNavigationDestination(
                    label: l10n.navCalendar,
                    icon: Icons.calendar_month_outlined,
                    selectedIcon: Icons.calendar_month,
                  ),
                  ShellTab.metadata => AppNavigationDestination(
                    label: l10n.metadataTitle,
                    icon: Icons.label_outlined,
                    selectedIcon: Icons.label,
                  ),
                  ShellTab.shareLinks => AppNavigationDestination(
                    label: l10n.shareLinks,
                    icon: Icons.link,
                  ),
                },
            ],
          ),
        ),
      ),
    );
  }
}
