import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// Color role of an [AppCard].
enum AppCardTone {
  /// The theme's regular card surface.
  surface,

  /// Highlights the main message of a screen (welcome, connected).
  primary,

  /// Reports a failure.
  error,
}

/// Surface that groups related content. Feature code uses this wrapper,
/// never Material's [Card] directly.
///
/// A [tone] other than [AppCardTone.surface] also recolors the content:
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
    final (Color, Color)? toneColors = switch (tone) {
      AppCardTone.surface => null,
      AppCardTone.primary => (
        colors.primaryContainer,
        colors.onPrimaryContainer,
      ),
      AppCardTone.error => (colors.errorContainer, colors.onErrorContainer),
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

    return Card(
      color: toneColors?.$1,
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
  }
}
