import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// Overlay style with a transparent status bar, whose status and navigation
/// bar icons contrast with the active theme [brightness]. The app's theme can
/// differ from the system's, so the system can't pick the icons itself.
SystemUiOverlayStyle edgeToEdgeOverlayStyle(Brightness brightness) =>
    SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: brightness == Brightness.dark
          ? Brightness.light
          : Brightness.dark,
      statusBarBrightness: brightness,
      systemNavigationBarIconBrightness: brightness == Brightness.dark
          ? Brightness.light
          : Brightness.dark,
    );

/// An edge-to-edge [Scaffold] with a transparent status bar and an optional
/// semi-transparent status-bar scrim over scrolling content.
class AppEdgeToEdgeScaffold extends StatelessWidget {
  const AppEdgeToEdgeScaffold({
    super.key,
    this.scaffoldKey,
    this.floatingActionButton,
    this.showStatusBarScrim = true,
    this.scrimKey,
    this.overlays = const [],
    required this.body,
  });

  final Key? scaffoldKey;
  final Widget? floatingActionButton;
  final bool showStatusBarScrim;
  final Key? scrimKey;

  /// Optional positioned overlays rendered above [body] and below the
  /// status-bar scrim.
  final List<Widget> overlays;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusBarHeight = MediaQuery.paddingOf(context).top;
    final overlayStyle = edgeToEdgeOverlayStyle(theme.brightness);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: Scaffold(
        key: scaffoldKey,
        floatingActionButton: floatingActionButton,
        body: Stack(
          children: [
            body,
            ...overlays,
            if (showStatusBarScrim && statusBarHeight > 0)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: statusBarHeight,
                child: IgnorePointer(
                  child: ColoredBox(
                    key: scrimKey,
                    color: theme.scaffoldBackgroundColor.withValues(
                      alpha: AppOpacityTokens.statusBarScrim,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A floating [SliverAppBar] sized for a full-width search bar inside an
/// [AppEdgeToEdgeScaffold]. It keeps the page background when it floats
/// back in over scrolled content, instead of the theme's scrolled-under
/// app bar colour, so it looks the same as at the top of the page.
class FloatingSearchSliverAppBar extends StatelessWidget {
  const FloatingSearchSliverAppBar({
    super.key,
    required this.child,
    this.leadingPadding = AppSpacingTokens.md,
    this.trailingPadding = AppSpacingTokens.md,
  });

  final Widget child;
  final double leadingPadding;
  final double trailingPadding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final overlayStyle = edgeToEdgeOverlayStyle(theme.brightness);
    return SliverAppBar(
      floating: true,
      backgroundColor: theme.scaffoldBackgroundColor,
      automaticallyImplyLeading: false,
      titleSpacing: 0,
      toolbarHeight: AppSizeTokens.searchBar,
      systemOverlayStyle: overlayStyle,
      title: Padding(
        padding: EdgeInsetsDirectional.only(
          start: leadingPadding,
          end: trailingPadding,
        ),
        child: child,
      ),
    );
  }
}
