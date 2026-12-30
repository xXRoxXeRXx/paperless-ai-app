import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_spring.dart';
import '../theme/app_tokens.dart';
import 'app_icon_button.dart';
import 'app_navigation_bar.dart';

/// Navigation between top-level destinations at the leading edge of a wide
/// screen: the Material 3 (Expressive) collapsed navigation rail
/// (`AppCollapsedNavigationRailTokens`), with icon and label as in the
/// [AppNavigationBar] it takes the place of. It is 96dp wide and grows where a
/// single word of a label needs more, and scrolls where the window is too low
/// for it. It pads for the system bars at its side itself.
class AppNavigationRail extends StatelessWidget {
  const AppNavigationRail({
    super.key,
    this.header,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
  });

  /// Shown above the destinations, such as the menu button.
  final Widget? header;
  final List<AppNavigationDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final atLeft = Directionality.of(context) == TextDirection.ltr;
    final compact =
        MediaQuery.sizeOf(context).height < AppBreakpoints.compactHeight;
    return Material(
      // The page's own background, which has the part of `surface` here.
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        left: atLeft,
        right: !atLeft,
        child: SizedBox(
          width: widthOf(context, destinations),
          child: SingleChildScrollView(
            // A tap on the status bar is for the page, not for the rail.
            primary: false,
            // The pills and their ink scroll and are cut off with the rest.
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: compact
                        ? AppCollapsedNavigationRailTokens.compactTopSpace
                        : AppCollapsedNavigationRailTokens.topSpace,
                  ),
                  if (header case final header?) ...[
                    Center(child: header),
                    SizedBox(
                      height: compact
                          ? AppCollapsedNavigationRailTokens.compactHeaderSpace
                          : AppCollapsedNavigationRailTokens.headerSpace,
                    ),
                  ],
                  for (final (index, destination) in destinations.indexed) ...[
                    if (index > 0)
                      const SizedBox(
                        height:
                            AppCollapsedNavigationRailTokens.itemVerticalGap,
                      ),
                    _RailTab(
                      // Chat can come and go before the last one.
                      key: ValueKey(destination.label),
                      destination: destination,
                      selected: index == selectedIndex,
                      positionLabel: localizations.tabLabel(
                        tabIndex: index + 1,
                        tabCount: destinations.length,
                      ),
                      onTap: () => onSelected(index),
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

  /// How wide a rail with [destinations] is without the system inset: so that
  /// no word of a label breaks, at least the token's width.
  static double widthOf(
    BuildContext context,
    List<AppNavigationDestination> destinations,
  ) {
    var width = AppCollapsedNavigationRailTokens.width;
    for (final destination in destinations) {
      final painter = navigationLabelPainter(context, destination.label)
        ..layout();
      width = math.max(
        width,
        painter.minIntrinsicWidth.ceilToDouble() +
            2 * AppCollapsedNavigationRailTokens.labelPadding,
      );
      painter.dispose();
    }
    return width;
  }
}

/// One destination of an [AppNavigationRail]: the icon in its pill above the
/// label.
class _RailTab extends StatelessWidget {
  const _RailTab({
    super.key,
    required this.destination,
    required this.selected,
    required this.positionLabel,
    required this.onTap,
  });

  final AppNavigationDestination destination;
  final bool selected;

  /// Which of the tabs this is, for screen readers, as in the bar.
  final String positionLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final stateLayer = colors.onSecondaryContainer;
    final pressedLayer = stateLayer.withValues(
      alpha: AppOpacityTokens.stateLayerPressed,
    );
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: selected,
        child: _PillInkResponse(
          onTap: onTap,
          hoverColor: stateLayer.withValues(
            alpha: AppOpacityTokens.stateLayerHovered,
          ),
          focusColor: pressedLayer,
          splashColor: pressedLayer,
          highlightColor: pressedLayer,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppCollapsedNavigationRailTokens.itemHeight,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppCollapsedNavigationRailTokens.labelPadding,
                vertical: AppNavigationBarTokens.verticalPadding,
              ),
              child: Column(
                children: [
                  SizedBox(
                    height: AppNavigationBarTokens.indicatorHeight,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        AppSpringBuilder(
                          target: selected ? 1 : 0,
                          // Going, it must not bounce back into sight.
                          spring: selected
                              ? AppMotionTokens.fastSpatial
                              : AppMotionTokens.fastEffects,
                          // Always there, so ink is drawn over it.
                          builder: (context, value) => Ink(
                            width:
                                AppNavigationBarTokens.indicatorWidth *
                                math.max(0, value),
                            height: AppNavigationBarTokens.indicatorHeight,
                            decoration: ShapeDecoration(
                              color: colors.secondaryContainer.withValues(
                                alpha: value.clamp(0, 1),
                              ),
                              shape: const StadiumBorder(),
                            ),
                          ),
                        ),
                        Icon(
                          selected
                              ? destination.selectedIcon ?? destination.icon
                              : destination.icon,
                          size: AppNavigationRailTokens.iconSize,
                          color: selected
                              ? colors.onSecondaryContainer
                              : colors.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppNavigationBarTokens.iconLabelGap),
                  MediaQuery.withClampedTextScaling(
                    maxScaleFactor: AppNavigationBarTokens.maxLabelScale,
                    child: Text(
                      destination.label,
                      textAlign: TextAlign.center,
                      style: theme.navigationBarTheme.labelTextStyle?.resolve({
                        if (selected) WidgetState.selected,
                      }),
                    ),
                  ),
                  Semantics(label: positionLabel),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Takes taps on all of a [_RailTab] and draws their ink in its pill.
class _PillInkResponse extends InkResponse {
  const _PillInkResponse({
    super.onTap,
    super.hoverColor,
    super.focusColor,
    super.splashColor,
    super.highlightColor,
    super.child,
  }) : super(
         containedInkWell: true,
         highlightShape: BoxShape.rectangle,
         customBorder: const StadiumBorder(),
       );

  @override
  RectCallback? getRectCallback(RenderBox referenceBox) =>
      () => Rect.fromLTWH(
        (referenceBox.size.width - AppNavigationBarTokens.indicatorWidth) / 2,
        AppNavigationBarTokens.verticalPadding,
        AppNavigationBarTokens.indicatorWidth,
        AppNavigationBarTokens.indicatorHeight,
      );
}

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
