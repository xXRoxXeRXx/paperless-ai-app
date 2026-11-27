import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// Color role of an [AppCard].
enum AppCardTone {
  /// The Ink card surface with a 1px hairline border.
  surface,

  /// Highlights the main message of a screen (welcome, connected): the
  /// soft accent tint with accent text.
  primary,

  /// The accent hero: a soft accent glow over the surface, framed by an
  /// accent hairline, for the one card a screen leads with (dashboard
  /// status, onboarding). Content keeps the regular text colours.
  hero,

  /// Reports a failure.
  error,
}

/// Surface that groups related content. Feature code uses this wrapper,
/// never Material's [Card] directly.
///
/// Legacy: the older Ink look, kept only for screens not yet migrated
/// (`docs/design.md`, "Not yet migrated"). New code groups rows in an
/// `AppSegmentedList` instead.
///
/// [AppCardTone.primary] and [AppCardTone.error] also recolor the content:
/// text styles read from `Theme.of(context)` below the card, plain text and
/// icons take the matching "on" color.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padded = true,
    this.tone = AppCardTone.surface,
    this.onTap,
  });

  final Widget child;

  /// False for content that brings its own padding, such as list items.
  final bool padded;

  final AppCardTone tone;

  /// Makes the whole card tappable, with the theme's ink response.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ink = context.ink;
    final (Color, Color)? toneColors = switch (tone) {
      AppCardTone.surface || AppCardTone.hero => null,
      AppCardTone.primary => (
        colors.primaryContainer,
        colors.onPrimaryContainer,
      ),
      AppCardTone.error => (colors.errorContainer, colors.onErrorContainer),
    };
    final border = switch (tone) {
      AppCardTone.surface => null,
      AppCardTone.primary ||
      AppCardTone.hero => ink.accent.withValues(alpha: 0.28),
      AppCardTone.error => ink.danger.withValues(alpha: 0.28),
    };

    Widget content = padded
        ? Padding(
            padding: const EdgeInsets.all(AppSpacingTokens.lg),
            child: child,
          )
        : child;
    if (toneColors case (_, final onColor)) {
      content = Theme(
        data: theme.copyWith(
          textTheme: theme.textTheme.apply(
            bodyColor: onColor,
            displayColor: onColor,
          ),
          iconTheme: theme.iconTheme.copyWith(color: onColor),
        ),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: onColor),
          child: IconTheme.merge(
            data: IconThemeData(color: onColor),
            child: content,
          ),
        ),
      );
    }
    if (onTap != null) content = InkWell(onTap: onTap, child: content);
    if (tone == AppCardTone.hero) {
      content = Ink(
        decoration: BoxDecoration(gradient: ink.heroGradient),
        child: content,
      );
    }

    return Card(
      color: toneColors?.$1,
      shape: border == null
          ? null
          : RoundedRectangleBorder(
              borderRadius: AppRadii.large,
              side: BorderSide(color: border, width: AppSizeTokens.hairline),
            ),
      clipBehavior: Clip.antiAlias,
      child: content,
    );
  }
}
