import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

/// Design tokens: the only place raw colours, radii, spacing and motion
/// values live. Feature widgets use these (or the theme built from them)
/// instead of hard-coding values.
abstract final class AppColorTokens {
  /// Brand seed for the Material 3 tonal palettes.
  static const seed = Color(0xFF2E6B5E);
}

/// Expressive shape scale (corner radii).
abstract final class AppShapeTokens {
  static const extraSmall = 4.0;
  static const small = 8.0;
  static const medium = 16.0;
  static const large = 24.0;
  static const extraLarge = 32.0;
  static const full = 999.0;
}

/// Spacing scale on a 4-point grid.
abstract final class AppSpacingTokens {
  /// Half a grid step, for hairline gaps inside small badges.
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
  /// Weight of emphasised text: Expressive headings, titles and labels,
  /// and the header row of a table.
  static const emphasis = FontWeight.w600;

  /// Code is set in this font family, at this share of the size of the
  /// text around it, so its wider letters do not look larger.
  static const monospaceFamily = 'monospace';
  static const monospaceScale = 0.875;
}

/// Sizes of icons and of fixed-width elements.
abstract final class AppSizeTokens {
  /// A small icon in a dense control, such as a compact icon button or a
  /// chip's avatar.
  static const iconSmall = 18.0;

  /// Width of a compact card in a horizontally scrolling strip, such as a
  /// chat answer's Sources.
  static const stripCardWidth = 240.0;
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
