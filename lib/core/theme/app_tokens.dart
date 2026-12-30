import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart' show BuildContext, MediaQuery;
import 'package:material_ui/material_ui.dart' show Springs;

export 'accent_tokens.dart';

// Design tokens: the only place raw colours, radii, spacing and motion
// values live. Feature widgets use these (or the theme built from them)
// instead of hard-coding values. Accent seeds are in `accent_tokens.dart`.

/// The Material 3 (Expressive) shape scale: corner radii named as the
/// Compose `ShapeTokens` name them (`CornerExtraSmall` … `CornerFull`).
abstract final class AppShapeTokens {
  static const extraSmall = 4.0;
  static const small = 8.0;
  static const medium = 12.0;
  static const large = 16.0;
  static const largeIncreased = 20.0;
  static const extraLarge = 28.0;
  static const full = 999.0;
}

/// Spacing scale on a 4-point grid.
abstract final class AppSpacingTokens {
  /// Half a grid step, for hairline gaps inside small badges and between
  /// the items of a segmented list.
  static const xxs = 2.0;
  static const xs = 4.0;
  static const sm = 8.0;

  /// A step and a half (Compose `MeasurementTokens.Space150`, 12dp): the
  /// side gutter of list pages and the margin around a snackbar.
  static const smd = 12.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
  static const xxl = 48.0;
}

/// Motion: the springs of Material 3 Expressive for what changes in place
/// (see `AppSpringController`), durations and curves for the rest, such as
/// scrolling to a position.
abstract final class AppMotionTokens {
  /// Position, size and shape of small elements; goes a little beyond its
  /// target before it rests (Compose `MotionSchemeKeyTokens.FastSpatial`).
  static const fastSpatial = Springs.expressiveFastSpatial;

  /// Colour and opacity of small elements, and whatever must not go beyond
  /// its target (`MotionSchemeKeyTokens.FastEffects`).
  static const fastEffects = Springs.expressiveFastEffects;

  /// How the items of a menu follow one another
  /// (`MotionSchemeKeyTokens.SlowEffects`).
  static const slowEffects = Springs.expressiveSlowEffects;

  static const short = Duration(milliseconds: 150);
  static const medium = Duration(milliseconds: 300);

  /// One round of a calm, repeating pulse, such as dots that show work
  /// in progress.
  static const pulse = Duration(milliseconds: 1400);

  /// Slight overshoot, for the rise of a dot within its repeating pulse,
  /// which has a fixed length. Everything else moves on the springs above.
  static const springy = Cubic(0.34, 1.36, 0.64, 1.0);
  static const standard = Curves.easeInOutCubicEmphasized;
}

/// Type adjustments on top of the Material type scale.
abstract final class AppTypeTokens {
  /// The bundled sans family of all text, Material 3's Roboto
  /// (`assets/fonts`, SIL OFL 1.1).
  static const family = 'Roboto';

  /// Roboto Bold, for the few texts the type scale's emphasised styles
  /// (such as `TextTheme.titleMediumEmphasized`) do not cover:
  ///
  /// - the greeting and the numbers of the stats on the Overview, which
  ///   stand out more than the Medium of the emphasised headlines and
  ///   large titles;
  /// - words within running text, such as bold Markdown and the matches in
  ///   a search snippet, which keep the size of the text around them.
  static const strongEmphasis = FontWeight.w700;

  /// Code and technical values (Document IDs, Instance URLs, versions) are
  /// set in this bundled font family, at this share of the size of the
  /// text around it, so its wider letters do not look larger.
  static const monospaceFamily = 'Roboto Mono';
  static const monospaceScale = 0.875;

  /// Line height of the month and day stacked in a Calendar date's badge
  /// (`CalendarDayBadge`), tighter than the type scale so that both lines
  /// fit the 56dp box at larger text sizes too.
  static const dayBadgeLineHeight = 1.1;
}

/// Sizes of icons and of fixed-width elements.
abstract final class AppSizeTokens {
  /// A small icon in a dense control, such as a compact icon button or a
  /// chip's avatar.
  static const iconSmall = 18.0;

  /// Width of the outline around an unselected selection mark, such as
  /// the round check on a Document card in multi-select (as wide as a
  /// Material 3 checkbox outline).
  static const selectionOutline = 2.0;

  /// Width of a 1dp divider line, such as the one above the navigation bar.
  static const hairline = 1.0;

  /// Widest a compact chip grows before its label ends in an ellipsis,
  /// such as a chat answer's Source.
  static const chipMaxWidth = 240.0;

  /// Diameter of a numbered step dot in a step indicator, such as the
  /// one guiding through connecting.
  static const stepDot = 28.0;

  /// Thickness of the bar joining the dots of a step indicator.
  static const stepBar = 2.0;

  /// Size of the large brand mark that heads the welcome screen
  /// (`StartScreen`).
  static const brandMarkLarge = 64.0;

  /// Diameter of a floating action button, such as the one adding
  /// Documents (`AddDocumentFab`).
  static const fab = 56.0;

  /// Size of the close icon in the button of an open floating action button
  /// menu (Compose `FabMenuBaselineTokens.CloseButtonIconSize`); closed, its
  /// icon is a standard [icon].
  static const fabMenuCloseIcon = 20.0;

  /// Space a list under a floating action button keeps free at its end,
  /// so the button never covers the last row: the button, its 16dp
  /// margin and 16dp more.
  static const fabClearance = fab + 2 * AppSpacingTokens.md;

  /// Height of a Material 3 search bar, such as the one in the Overview's
  /// app bar.
  static const searchBar = 56.0;

  /// Minimum height of a Material 3 three-line list item.
  static const threeLineListItem = 88.0;

  /// A standard icon, such as the one in a list row's tonal circle.
  static const icon = 24.0;

  /// Diameter of the user's profile picture in an app bar.
  static const avatar = 32.0;

  /// Width of the ring in the accent colour around the user's profile
  /// picture in the Overview's app bar, and the space between the two.
  static const avatarRing = 2.0;
  static const avatarRingGap = 1.0;

  /// Diameter of the tonal circle behind a list row's leading icon.
  static const tonalIcon = 40.0;

  /// A large icon heading a whole-area state, such as an empty list or a
  /// failure (`AppStateView`).
  static const stateIcon = 48.0;
}

/// Opacity values for translucent overlays.
abstract final class AppOpacityTokens {
  /// Semi-transparent status bar scrim over scrolling content when a floating
  /// app bar scrolls away (Overview).
  static const statusBarScrim = 0.72;

  /// Material 3 disabled content opacity (38%).
  static const disabledContent = 0.38;

  /// State layer over a hovered surface (Compose
  /// `StateTokens.HoverStateLayerOpacity`).
  static const stateLayerHovered = 0.08;

  /// State layer over a pressed or focused surface (Compose
  /// `StateTokens.PressedStateLayerOpacity` and `FocusStateLayerOpacity`).
  static const stateLayerPressed = 0.10;

  /// Translucent fill for non-active text search matches painted over a PDF page.
  static const pdfSearchMatch = 0.32;

  /// Translucent fill for the active text search match painted over a PDF page.
  static const pdfSearchActiveMatch = 0.52;
}

/// Ready-made radii built from [AppShapeTokens].
abstract final class AppRadii {
  static const medium = BorderRadius.all(
    Radius.circular(AppShapeTokens.medium),
  );
  static const large = BorderRadius.all(Radius.circular(AppShapeTokens.large));
  static const extraLarge = BorderRadius.all(
    Radius.circular(AppShapeTokens.extraLarge),
  );
  static const full = BorderRadius.all(Radius.circular(AppShapeTokens.full));
}

/// Window widths at which layouts adapt, after the Material 3 window size
/// classes.
abstract final class AppBreakpoints {
  /// From this width on (the expanded class: tablets in landscape, wide
  /// windows) the tabs are in a navigation rail, and a list and the item
  /// opened from it sit side by side.
  static const expanded = 840.0;

  /// Whether the window is at least [expanded] wide. Layouts ask for the
  /// window, not for the room beside the navigation rail, so they all change
  /// at the same width.
  static bool isExpanded(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= expanded;

  /// Below this window height (the compact height class: phones in landscape)
  /// spacing gives way to content.
  static const compactHeight = 480.0;

  /// Width of the list pane beside an opened item.
  static const listPaneWidth = 360.0;

  /// Widest a column of running text gets, such as a chat conversation;
  /// wider windows centre it.
  static const readingWidth = 720.0;
}

/// The Material 3 snackbar, as the Jetpack Compose Material 3 sources
/// give it (`SnackbarTokens`, `Snackbar.kt`, `SnackbarHost.kt`;
/// `docs/design.md`, Snackbars). Colours are the colour roles set in the
/// theme: the container on `inverseSurface`, the message in
/// `onInverseSurface` (`bodyMedium`), the action in `inversePrimary`
/// (`labelLarge`). Flutter's floating snack bar already pads its message
/// 16dp at the start and 14dp above and below, which gives the spec's
/// 48dp single-line and 68dp two-line heights.
abstract final class AppSnackBarTokens {
  /// Corner radius of the container (`ContainerShape`, `CornerExtraSmall`).
  static const containerRadius = AppShapeTokens.extraSmall;

  /// Shadow elevation of the container (`ContainerElevation`, elevation
  /// level 3).
  static const elevation = 6.0;

  /// Space between the floating snack bar and the screen edges (the 12dp
  /// padding `SnackbarHost` puts around each snackbar).
  static const margin = AppSpacingTokens.smd;
}

/// The Material 3 Expressive menu, as the Jetpack Compose Material 3
/// tokens give it (`StandardMenuTokens`, `SegmentedMenuTokens` 24.1.2 and
/// `MenuDefaults`; `docs/design.md`, Menus). Colours are the colour roles
/// set in the theme: the container on `surfaceContainerLow`, labels in
/// `onSurface`, leading icons in `onSurfaceVariant`, the selected item on
/// `tertiaryContainer` with `onTertiaryContainer` content.
abstract final class AppMenuTokens {
  /// Corner radius of the menu container (`CornerLarge`).
  static const containerRadius = 16.0;

  /// Shadow elevation of the menu container (elevation level 2).
  static const elevation = 3.0;

  /// Space above the first and below the last item.
  static const verticalPadding = 2.0;

  /// Space between the container's sides and its items, which are
  /// shaped surfaces of their own.
  static const itemInset = 4.0;

  /// Minimum height of an item.
  static const itemHeight = 44.0;

  /// Narrowest and widest an item gets; longer labels end in an
  /// ellipsis.
  static const itemMinWidth = 112.0;
  static const itemMaxWidth = 280.0;

  /// Padding inside an item, at its start and end and above and below
  /// the label.
  static const itemHorizontalPadding = 12.0;
  static const itemVerticalPadding = 12.0;

  /// Corner radius of an item, and of the selected item of a choice menu.
  static const itemRadius = 4.0;
  static const selectedItemRadius = 12.0;

  /// Size of an item's leading icon, and the space between it and the
  /// label.
  static const iconSize = 20.0;
  static const iconGap = 8.0;
}

/// The Material 3 (Expressive) connected button group, small size, as the
/// Jetpack Compose Material 3 sources give it
/// (`ConnectedButtonGroupSmallTokens`, `ButtonSmallTokens`,
/// `ButtonGroupDefaults` and `ToggleButtonDefaults`; `docs/design.md`,
/// Button groups). Colours are the colour roles of a filled toggle button
/// (`FilledButtonTokens`): unselected buttons on `itemSurface`
/// (`surfaceContainerLowest` in light mode, `surfaceContainer` in dark mode)
/// with `onSurfaceVariant` labels, the selected one on `primary` with
/// `onPrimary`. Labels are `labelLarge`.
abstract final class AppButtonGroupTokens {
  /// Height of a button (`ContainerHeight`); its touch target is 48dp.
  static const height = 40.0;

  /// Space between the buttons (`BetweenSpace`, `Space25`).
  static const gap = AppSpacingTokens.xxs;

  /// Radius of the group's outer corners (`ContainerShape`,
  /// `CornerFull`): half the height.
  static const outerRadius = height / 2;

  /// Radius of the corners where two buttons meet
  /// (`InnerCornerCornerSize`, `CornerValueSmall`), and while one is
  /// pressed (`PressedInnerCornerCornerSize`, `CornerValueExtraSmall`).
  /// The selected button is fully round (`connectedButtonCheckedShape`).
  static const innerRadius = AppShapeTokens.small;
  static const pressedInnerRadius = AppShapeTokens.extraSmall;

  /// Space before and after a label (`LeadingSpace`, `TrailingSpace`,
  /// `Space200`).
  static const horizontalPadding = AppSpacingTokens.md;
}

/// The Material 3 filled card, as Jetpack Compose `FilledCardTokens`
/// gives it (`docs/design.md`, Cards). Colours are colour roles: the
/// container on `cardSurface` (`surfaceContainerLowest` in light mode,
/// `surfaceContainerHighest` in dark mode); while selected it takes the
/// selected list item's `secondaryContainer` with `onSecondaryContainer`
/// content, so a list and a grid show the open Document alike.
abstract final class AppCardTokens {
  /// Corner radius of a card (`ContainerShape`, `CornerMedium`).
  static const containerRadius = AppShapeTokens.medium;

  /// Shadow elevation of a filled card (`ContainerElevation`, level 0).
  static const elevation = 0.0;

  /// Padding inside a card's text area.
  static const contentPadding = AppSpacingTokens.smd;

  /// Space between cards in a grid.
  static const gridSpacing = AppSpacingTokens.sm;

  /// Widest a card grows before another column is added: 2 columns on
  /// phones and in the 360dp split pane, 3–4 on wider screens.
  static const gridMaxCrossAxisExtent = 200.0;

  /// Aspect ratio of a card's top media preview (4:3).
  static const mediaAspectRatio = 4 / 3;

  /// Width of a compact card in the Overview's horizontal Pinned Documents
  /// strip: fits roughly two and a third cards on a phone so horizontal
  /// scrolling is immediately visible.
  static const pinnedCardWidth = 148.0;
}

/// The stats of the Overview (`OverviewStatsStrip`): a large card with the
/// total of Documents beside smaller ones stacked on top of each other.
abstract final class AppStatsTokens {
  /// Corner radius of the large card (`CornerLargeIncreased`) and of the
  /// small ones (`CornerLarge`).
  static const heroRadius = AppShapeTokens.largeIncreased;
  static const tileRadius = AppShapeTokens.large;

  /// Shares of the width the large card and the small ones take.
  static const heroFlex = 23;
  static const tileFlex = 20;

  /// Lowest height of the large card.
  static const heroMinHeight = 126.0;

  /// Size and corner radius of the box behind an icon.
  static const iconBox = 36.0;
  static const iconBoxRadius = AppShapeTokens.medium;

  /// Opacity of the box behind the large card's icon, in `onPrimary`.
  static const heroIconBoxOpacity = 0.18;

  /// The faint Document in the corner of the large card: its size, its
  /// opacity and how far it runs over the edges.
  static const heroArtSize = 96.0;
  static const heroArtOpacity = 0.14;
  static const heroArtOverhang = 14.0;
}

/// The page grid of Edit pages: filled cards (`AppCardTokens`) holding a
/// page image above its number and actions.
abstract final class AppPageEditorTokens {
  /// Widest a page card grows before another column is added: 2–3
  /// columns on phones, more on wider screens.
  static const tileMaxWidth = 180.0;

  /// Width to height of a page card: room for a portrait A4 page image
  /// and the 48dp row of its number and actions below.
  static const tileAspectRatio = 0.62;

  /// The icon before the name of a new Document at the start of a part.
  static const partIconSize = 16.0;

  /// Width of the outline around the card a dragged page would land on.
  static const dropOutline = 2.0;
}

/// The Material 3 (Expressive) list, as Jetpack Compose `ListTokens`
/// gives it (`docs/design.md`, Lists). Colours are colour roles: a
/// segment on `itemSurface` (`surfaceContainerLowest` on the
/// `surfaceContainer` page in light mode, `surfaceContainer` on the `surface`
/// page in dark mode), a selected item on `secondaryContainer` with every
/// text and icon in `onSecondaryContainer`.
abstract final class AppListTokens {
  /// Radius of a segmented list's outer corners (`ContainerShape`,
  /// `CornerLarge`).
  static const containerRadius = AppShapeTokens.large;

  /// Radius of the corners where two segments meet.
  static const segmentInnerRadius = AppShapeTokens.extraSmall;

  /// Size of a leading image, such as a Document thumbnail or a calendar
  /// date (`ItemLeadingImageWidth`/`Height`).
  static const leadingImage = 56.0;

  /// Radius of a leading image (`ItemLeadingImageExpressiveShape`,
  /// `CornerSmall`).
  static const leadingImageRadius = AppShapeTokens.small;

  /// Diameter of a leading avatar (`ItemLeadingAvatarSize`).
  static const leadingAvatar = 40.0;
}

/// The Material 3 Expressive wavy progress bar (`AppProgressBar`), as
/// Jetpack Compose gives it (`LinearProgressIndicatorTokens`,
/// `WavyProgressIndicatorDefaults`; `docs/design.md`, Loading). Colours are
/// colour roles: the active part and the stop indicator in `primary`, the
/// track in `secondaryContainer`.
abstract final class AppProgressBarTokens {
  /// Thickness of the wave and of the track (`ActiveThickness`,
  /// `TrackThickness`).
  static const thickness = 4.0;

  /// How far the wave swings to either side (`ActiveWaveAmplitude`).
  static const amplitude = 3.0;

  /// Height of the whole bar, with room for the wave (`Height`).
  static const height = thickness + 2 * amplitude;

  /// Length of a wave (`ActiveWaveWavelength`), and while it is not known
  /// how much is done (`IndeterminateActiveWaveWavelength`).
  static const wavelength = 40.0;
  static const indeterminateWavelength = 20.0;

  /// Space between the active part and the track (`TrackActiveSpace`).
  static const gap = AppSpacingTokens.xs;

  /// Diameter of the dot at the end of the track (`StopSize`).
  static const stopSize = 4.0;

  /// The active part is flat up to and from these shares
  /// (`indicatorAmplitude`).
  static const waveFrom = 0.1;
  static const waveUntil = 0.95;
}

/// Pull to refresh (`AppRefresh`), as Jetpack Compose's
/// `PullToRefreshDefaults` gives it. The indicator is flat
/// (`LoadingIndicatorElevation`, level 0).
abstract final class AppRefreshTokens {
  /// How far below the edge the indicator ends while refreshing
  /// (`PositionalThreshold`).
  static const distance = 80.0;

  /// Size of the indicator (`LoadingIndicatorTokens.ContainerHeight`).
  static const indicator = 48.0;
}

/// The Material 3 (Expressive) extra-small icon button, as Jetpack Compose
/// `IconButtonXSmallTokens` gives it: a subtle row of actions under
/// content (`AppIconButton.compact`). Its touch target stays 48dp.
abstract final class AppIconButtonTokens {
  /// Size of the container (`ContainerHeight`).
  static const xSmallContainer = 32.0;

  /// Size of the icon (`IconSize`).
  static const xSmallIcon = 20.0;

  /// Space on either side of the icon (`DefaultLeadingSpace`, `Space75`).
  static const xSmallPadding = 6.0;

  /// The small round badge over a picture (`AppIconButton.badge`), such as
  /// the pin on a pinned Document: its container and its icon.
  static const badgeContainer = 24.0;
  static const badgeIcon = 16.0;
}

/// The Material 3 navigation bar, as Jetpack Compose gives it
/// (`NavigationBarTokens`, `NavigationBarVerticalItemTokens`,
/// `ShortNavigationBar.kt`; `docs/design.md`, Navigation bar).
abstract final class AppNavigationBarTokens {
  /// Height without the system inset (`ContainerHeight`).
  static const height = 64.0;

  /// Size of the pill behind the selected icon (`ActiveIndicatorWidth`,
  /// `ActiveIndicatorHeight`).
  static const indicatorWidth = 56.0;
  static const indicatorHeight = 32.0;

  /// Space between the pill and the label (`ActiveIndicatorIconLabelSpace`,
  /// `Space50`).
  static const iconLabelGap = AppSpacingTokens.xs;

  /// Least space above the pill and below the label
  /// (`ContainerBetweenSpace`, `Space75`).
  static const verticalPadding = 6.0;

  /// Largest text scale of a label, which `NavigationBar` sets.
  static const maxLabelScale = 1.3;
}

/// The Material 3 (Expressive) collapsed navigation rail with the tabs on wide
/// screens, as Jetpack Compose gives it (`NavigationRailCollapsedTokens`,
/// `NavigationRailBaselineItemTokens`, `NavigationRailVerticalItemTokens`,
/// `WideNavigationRail.kt`; `docs/design.md`, Navigation rail). The pill, its
/// gap to the label and the space around them are those of the navigation bar
/// ([AppNavigationBarTokens]).
abstract final class AppCollapsedNavigationRailTokens {
  /// Least width without the system inset (`ContainerWidth`).
  static const width = 96.0;

  /// Space above the header (`TopSpace`), and in a window of compact height.
  static const topSpace = 44.0;
  static const compactTopSpace = AppSpacingTokens.xs;

  /// Space between the header and the first item (`HeaderSpaceMinimum`,
  /// `Space500`), and in a window of compact height.
  static const headerSpace = 40.0;
  static const compactHeaderSpace = AppSpacingTokens.sm;

  /// Least height of an item (`ContainerHeight`).
  static const itemHeight = 64.0;

  /// Vertical space between items (`ItemVerticalSpace`, `Space50`).
  static const itemVerticalGap = AppSpacingTokens.xs;

  /// Least space beside a label.
  static const labelPadding = AppSpacingTokens.xs;
}

/// The Material 3 (Expressive) modal expanded navigation rail, as Jetpack
/// Compose Material 3 gives it (`NavigationRailExpandedTokens`,
/// `NavigationRailHorizontalItemTokens`, `NavigationRailBaselineItemTokens`,
/// `NavigationRailCollapsedTokens`, `NavigationRailColorTokens`, `ScrimTokens`,
/// `WideNavigationRail.kt`; `docs/design.md`, Navigation rail). Colours are
/// colour roles: the modal container on `surfaceContainer`, the active
/// indicator on `secondaryContainer` with `onSecondaryContainer` icon and
/// `secondary` label, inactive items in `onSurfaceVariant`, scrim in `scrim`
/// at 32%.
abstract final class AppNavigationRailTokens {
  /// Narrowest and widest an expanded rail grows (`ContainerWidthMinimum`,
  /// `ContainerWidthMaximum`).
  static const minWidth = 220.0;
  static const maxWidth = 360.0;

  /// Target share of the screen width (3/4 on phones), clamped between
  /// [minWidth] and [maxWidth] while respecting [endClearance].
  static const widthFraction = 0.75;

  /// Minimum space left free beside the modal rail on narrow screens so the
  /// scrim remains tappable.
  static const endClearance = 56.0;

  /// Corner radius of the modal container's trailing edge
  /// (`ModalContainerShape`, `CornerLarge`).
  static const modalContainerRadius = AppShapeTokens.large;

  /// Shadow elevation of the modal container (`ModalContainerElevation`,
  /// elevation level 2).
  static const modalElevation = 3.0;

  /// Opacity of the scrim behind the modal rail
  /// (`ScrimTokens.ContainerOpacity`).
  static const scrimOpacity = 0.32;

  /// Horizontal inset of the header and items inside the rail
  /// (`WNRItemHorizontalPadding`).
  static const horizontalPadding = 20.0;

  /// Space between the header and the first item.
  static const headerBottomGap = AppSpacingTokens.md;

  /// Height of an expanded horizontal item and its active pill indicator
  /// (`ActiveIndicatorHeight`).
  static const itemHeight = 56.0;

  /// Leading and trailing padding inside an item (`FullWidthLeadingSpace`,
  /// `FullWidthTrailingSpace`, `Space200`).
  static const itemHorizontalPadding = AppSpacingTokens.md;

  /// Horizontal gap between an item's icon and its label (`IconLabelSpace`,
  /// `Space100`).
  static const iconLabelGap = AppSpacingTokens.sm;

  /// Size of an item's icon (`IconSize`).
  static const iconSize = AppSizeTokens.icon;

  /// Vertical space between items (`ItemVerticalSpace`, `Space50`).
  static const itemVerticalGap = AppSpacingTokens.xs;

  /// Minimum width and height of a trailing count badge pill inside an
  /// expanded rail item (`BadgeTokens.LargeSize`).
  static const badgeMinWidth = 24.0;
  static const badgeMinHeight = 20.0;

  /// Diameter of the small status dot shown on `AppShellMenuButton` when
  /// uploads are active or failed (`BadgeTokens.Size`, 6–8 dp).
  static const menuStatusDotSize = 8.0;

  /// Top and trailing inset positioning the status dot at the corner of the
  /// 24 dp menu icon inside the 48 dp `AppIconButton`.
  static const menuStatusDotInset = 10.0;
}

/// Curated tag colour presets and swatch contrast tokens for the Metadata
/// tag editor.
abstract final class AppTagColorTokens {
  /// Curated `#rrggbb` tag colour presets offered when creating or editing
  /// a tag.
  static const presets = <Color>[
    Color(0xFFEF4444), // red
    Color(0xFFF97316), // orange
    Color(0xFFF59E0B), // amber
    Color(0xFF22C55E), // green
    Color(0xFF14B8A6), // teal
    Color(0xFF06B6D4), // cyan
    Color(0xFF3B82F6), // blue
    Color(0xFF6366F1), // indigo
    Color(0xFF8B5CF6), // violet
    Color(0xFFEC4899), // pink
    Color(0xFF64748B), // slate
    Color(0xFFA6CEE3), // light blue
  ];

  /// Checkmark colour on dark tag swatches.
  static const lightForeground = Color(0xFFFFFFFF);

  /// Checkmark colour on light tag swatches.
  static const darkForeground = Color(0xFF000000);
}
