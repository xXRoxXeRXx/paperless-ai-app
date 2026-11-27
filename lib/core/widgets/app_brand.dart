import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'app_pill.dart';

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
    final ink = context.ink;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: ink.accentGradient,
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.auto_awesome,
            size: iconSize ?? size / 2,
            color: ink.onAccent,
          ),
        ),
      ),
    );
  }
}

/// The logo mark with the name "Paperless-AI" and, when given, a version
/// pill in Roboto Mono (upstream `Wordmark`).
class AppWordmark extends StatelessWidget {
  const AppWordmark({super.key, this.version, this.size = 32});

  /// Shown as `v{version}`.
  final String? version;
  final double size;

  /// The product name; a brand, not translated.
  static const name = 'Paperless-AI';

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleMedium;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppBrandMark(size: size),
        const SizedBox(width: AppSpacingTokens.sm),
        Flexible(
          child: Text(
            name,
            overflow: TextOverflow.ellipsis,
            style: style?.copyWith(
              color: context.ink.text,
              fontWeight: AppTypeTokens.emphasis,
              letterSpacing: (style.fontSize ?? 16) * -0.02,
            ),
          ),
        ),
        if (version case final version?) ...[
          const SizedBox(width: AppSpacingTokens.sm),
          Flexible(child: AppPill(label: 'v$version', monospace: true)),
        ],
      ],
    );
  }
}
