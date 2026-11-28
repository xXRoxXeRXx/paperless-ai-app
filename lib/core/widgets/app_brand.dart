import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// The Paperless-AI logo mark (bundled `assets/brand/logo.png`, from
/// `clusterzx/paperless-ai`, MIT). Decorative: screen readers skip it, the
/// text next to it names the app.
class AppBrandMark extends StatelessWidget {
  const AppBrandMark({super.key, this.size = 32});

  static const asset = 'assets/brand/logo.png';

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Image.asset(
      asset,
      width: size,
      height: size,
      filterQuality: FilterQuality.medium,
    ),
  );
}

/// The mark of what the Instance's AI says and offers: a sparkle on a
/// circle in the accent gradient, [size] across. Heads every answer and
/// greets an empty chat. Decorative: screen readers skip it.
class AppAiMark extends StatelessWidget {
  const AppAiMark({super.key, required this.size, this.iconSize});

  final double size;

  /// Half of [size] unless given.
  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [colors.primary, colors.tertiary],
            ),
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.auto_awesome,
            size: iconSize ?? size / 2,
            color: colors.onPrimary,
          ),
        ),
      ),
    );
  }
}

/// The logo mark with the name "Paperless-AI" beside it, in `titleMedium`
/// Medium on `onSurface` (upstream `Wordmark`).
class AppWordmark extends StatelessWidget {
  const AppWordmark({super.key, this.size = 32});

  final double size;

  /// The product name; a brand, not translated.
  static const name = 'Paperless-AI';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppBrandMark(size: size),
        const SizedBox(width: AppSpacingTokens.sm),
        Flexible(
          child: Text(
            name,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurface,
              fontWeight: AppTypeTokens.emphasis,
            ),
          ),
        ),
      ],
    );
  }
}
