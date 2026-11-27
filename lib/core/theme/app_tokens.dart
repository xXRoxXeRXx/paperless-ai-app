import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

export 'ink_tokens.dart';

// Design tokens: the only place raw colours, radii, spacing and motion
// values live. Feature widgets use these (or the theme built from them)
// instead of hard-coding values. Colours are in `ink_tokens.dart`.

/// Expressive shape scale (corner radii).
abstract final class AppShapeTokens {
  static const extraSmall = 4.0;
  static const small = 8.0;

  /// Text fields and search fields.
  static const input = 10.0;
  static const medium = 16.0;
  static const large = 24.0;
  static const extraLarge = 32.0;
  static const full = 999.0;
}

/// Spacing scale on a 4-point grid.
abstract final class AppSpacingTokens {
  /// Half a grid step, for hairline gaps inside small badges and between
  /// the items of a segmented list.
  static const xxs = 2.0;
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
  static const xxl = 48.0;
}

/// Spring-style motion: durations and easing curves.
abstract final class AppMotionTokens {
  static const short = Duration(milliseconds: 150);
  static const medium = Duration(milliseconds: 300);
  static const long = Duration(milliseconds: 500);

  /// One round of a calm, repeating pulse, such as dots that show work
  /// in progress.
  static const pulse = Duration(milliseconds: 1400);

  /// Slight overshoot, used for expressive entrances.
  static const springy = Cubic(0.34, 1.36, 0.64, 1.0);
  static const standard = Curves.easeInOutCubicEmphasized;
}

/// Type adjustments on top of the Material type scale.
abstract final class AppTypeTokens {
  /// The bundled sans family of all text, Material 3's Roboto
  /// (`assets/fonts`, SIL OFL 1.1).
  static const family = 'Roboto';

  /// Weight of emphasised text, such as the header row of a table:
  /// Roboto Medium, the weight Material 3 emphasises with.
  static const emphasis = FontWeight.w500;

  /// Code and technical values (Document IDs, Instance URLs, versions) are
  /// set in this bundled font family, at this share of the size of the
  /// text around it, so its wider letters do not look larger.
  static const monospaceFamily = 'Roboto Mono';
  static const monospaceScale = 0.875;
}

/// Sizes of icons and of fixed-width elements.
abstract final class AppSizeTokens {
  /// A small icon in a dense control, such as a compact icon button or a
  /// chip's avatar.
  static const iconSmall = 18.0;

  /// Diameter of a colour swatch in the accent picker.
  static const swatch = 36.0;

  /// Width of the hairline border around cards, inputs and badges.
  static const hairline = 1.0;

  /// Widest a compact chip grows before its label ends in an ellipsis,
  /// such as a chat answer's Source.
  static const chipMaxWidth = 240.0;

  /// Diameter of a numbered step dot in a step indicator, such as the
  /// one guiding through connecting.
  static const stepDot = 28.0;

  /// Thickness of the bar joining the dots of a step indicator.
  static const stepBar = 2.0;

  /// Diameter of a floating action button, such as the Overview's
  /// Speed-Dial.
  static const fab = 56.0;

  /// Height of a Material 3 search bar, such as the one in the Overview's
  /// app bar.
  static const searchBar = 56.0;

  /// Minimum height of a Material 3 three-line list item.
  static const threeLineListItem = 88.0;

  /// A standard icon, such as the one in a list row's tonal circle.
  static const icon = 24.0;

  /// Diameter of the tonal circle behind a list row's leading icon.
  static const tonalIcon = 40.0;

  /// A large icon heading a whole-area state, such as an empty list or a
  /// failure (`AppStateView`).
  static const stateIcon = 48.0;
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
  /// windows) a list and the item opened from it sit side by side.
  static const expanded = 840.0;

  /// Width of the list pane beside an opened item.
  static const listPaneWidth = 360.0;

  /// Widest a column of running text gets, such as a chat conversation;
  /// wider windows centre it.
  static const readingWidth = 720.0;
}
