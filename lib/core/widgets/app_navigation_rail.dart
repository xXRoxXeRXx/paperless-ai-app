import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import 'app_icon_button.dart';

/// One destination in an [AppModalNavigationRail].
class AppNavigationRailDestination {
  const AppNavigationRailDestination({
    required this.label,
    required this.icon,
    this.selectedIcon,
    this.selected = false,
    this.badgeCount = 0,
    this.badgeIsError = false,
    required this.onSelected,
  });

  final String label;
  final IconData icon;
  final IconData? selectedIcon;
  final bool selected;

  /// Optional count shown as a trailing badge when greater than 0.
  final int badgeCount;

  /// Highlights the trailing badge in the error color scheme when true.
  final bool badgeIsError;
  final VoidCallback onSelected;
}

/// Material 3 (Expressive) modal expanded navigation rail, built from the
/// Compose tokens in [AppNavigationRailTokens] (`NavigationRailExpandedTokens`,
/// `NavigationRailHorizontalItemTokens`, `NavigationRailBaselineItemTokens`,
/// `NavigationRailColorTokens`, `WideNavigationRail.kt`).
///
/// Replaces the deprecated Material 3 navigation drawer. Intended to be hosted
/// in `Scaffold.drawer` so the scaffold provides native edge-swipe gestures,
/// system back dismissal and modal scrim (`AppNavigationRailTokens.scrimOpacity`).
class AppModalNavigationRail extends StatelessWidget {
  const AppModalNavigationRail({
    super.key,
    this.header,
    required this.destinations,
    required this.closeTooltip,
    required this.semanticLabel,
    required this.onClose,
  });

  /// Optional leading header shown at the top of the rail beside the close
  /// button (for example `AppWordmark`).
  final Widget? header;
  final List<AppNavigationRailDestination> destinations;
  final String closeTooltip;
  final String semanticLabel;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final maxWidth = math.max(
      AppNavigationRailTokens.minWidth,
      math.min(
        AppNavigationRailTokens.maxWidth,
        screenWidth - AppNavigationRailTokens.endClearance,
      ),
    );
    final width = (screenWidth * AppNavigationRailTokens.widthFraction).clamp(
      AppNavigationRailTokens.minWidth,
      maxWidth,
    );
    final closeButton = AppIconButton(
      icon: Icons.menu_open,
      tooltip: closeTooltip,
      onPressed: onClose,
    );

    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: semanticLabel,
      child: SizedBox(
        width: width,
        child: Material(
          color: colors.surfaceContainer,
          elevation: AppNavigationRailTokens.modalElevation,
          surfaceTintColor: Colors.transparent,
          shadowColor: colors.shadow,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadiusDirectional.only(
              topEnd: Radius.circular(
                AppNavigationRailTokens.modalContainerRadius,
              ),
              bottomEnd: Radius.circular(
                AppNavigationRailTokens.modalContainerRadius,
              ),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            right: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: header != null
                      ? const EdgeInsetsDirectional.only(
                          start: AppNavigationRailTokens.horizontalPadding,
                          // Aligns the 48dp icon button with the 20dp trailing
                          // inset of the items below (12dp internal icon inset
                          // + 8dp = 20dp to the icon's trailing edge).
                          end: AppSpacingTokens.sm,
                          top: AppSpacingTokens.xs,
                          bottom: AppNavigationRailTokens.headerBottomGap,
                        )
                      : const EdgeInsetsDirectional.only(
                          // Aligns the 48dp icon button with the 20dp horizontal
                          // inset of the items below (12dp internal icon inset +
                          // 8dp = 20dp to the icon's leading edge).
                          start: AppSpacingTokens.sm,
                          end: AppNavigationRailTokens.horizontalPadding,
                          top: AppSpacingTokens.xs,
                          bottom: AppNavigationRailTokens.headerBottomGap,
                        ),
                  child: header != null
                      ? Row(
                          children: [
                            Expanded(child: header!),
                            const SizedBox(width: AppSpacingTokens.sm),
                            closeButton,
                          ],
                        )
                      : Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: closeButton,
                        ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsetsDirectional.only(
                      start: AppNavigationRailTokens.horizontalPadding,
                      end: AppNavigationRailTokens.horizontalPadding,
                      bottom: AppSpacingTokens.md,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < destinations.length; i++) ...[
                          if (i > 0)
                            const SizedBox(
                              height: AppNavigationRailTokens.itemVerticalGap,
                            ),
                          _RailItem(destination: destinations[i]),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({required this.destination});

  final AppNavigationRailDestination destination;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selected = destination.selected;
    final iconColor = selected
        ? colors.onSecondaryContainer
        : colors.onSurfaceVariant;
    final labelColor = selected ? colors.secondary : colors.onSurfaceVariant;
    final stateLayer = colors.onSecondaryContainer;
    final pressedLayer = stateLayer.withValues(
      alpha: AppOpacityTokens.stateLayerPressed,
    );
    const shape = StadiumBorder();

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? colors.secondaryContainer : Colors.transparent,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: shape,
          hoverColor: stateLayer.withValues(
            alpha: AppOpacityTokens.stateLayerHovered,
          ),
          focusColor: pressedLayer,
          splashColor: pressedLayer,
          highlightColor: pressedLayer,
          onTap: destination.onSelected,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppNavigationRailTokens.itemHeight,
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: AppNavigationRailTokens.itemHorizontalPadding,
              ),
              child: Row(
                children: [
                  Icon(
                    selected
                        ? (destination.selectedIcon ?? destination.icon)
                        : destination.icon,
                    size: AppNavigationRailTokens.iconSize,
                    color: iconColor,
                  ),
                  const SizedBox(width: AppNavigationRailTokens.iconLabelGap),
                  Expanded(
                    child: Text(
                      destination.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: labelColor,
                      ),
                    ),
                  ),
                  if (destination.badgeCount > 0) ...[
                    const SizedBox(width: AppSpacingTokens.sm),
                    _RailBadge(
                      count: destination.badgeCount,
                      isError: destination.badgeIsError,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RailBadge extends StatelessWidget {
  const _RailBadge({required this.count, required this.isError});

  final int count;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final background = isError ? colors.error : colors.primaryContainer;
    final foreground = isError ? colors.onError : colors.onPrimaryContainer;
    final label = count > 99 ? '99+' : '$count';
    return Container(
      constraints: const BoxConstraints(
        minWidth: AppNavigationRailTokens.badgeMinWidth,
        minHeight: AppNavigationRailTokens.badgeMinHeight,
      ),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacingTokens.xs),
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        color: background,
        shape: const StadiumBorder(),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(color: foreground),
      ),
    );
  }
}
