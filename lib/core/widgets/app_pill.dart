import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// Colour role of an [AppPill].
enum AppPillTone {
  /// Hairline border on the surface, muted text: version numbers, counts.
  neutral,

  /// Soft accent tint with accent text: tags, active modes, AI highlights.
  accent,

  /// Soft status tints with their status text.
  success,
  warning,
  danger,
}

/// A small, fully rounded label, such as a tag, a version or a status.
/// Feature code uses this wrapper, never Material's [Chip] for static
/// labels.
class AppPill extends StatelessWidget {
  const AppPill({
    super.key,
    required this.label,
    this.icon,
    this.tone = AppPillTone.neutral,
    this.monospace = false,
  });

  final String label;
  final IconData? icon;
  final AppPillTone tone;

  /// Sets the label in Geist Mono, for technical values such as versions.
  final bool monospace;

  @override
  Widget build(BuildContext context) {
    final ink = context.ink;
    final (background, foreground, border) = switch (tone) {
      AppPillTone.neutral => (ink.surface, ink.muted, ink.border),
      AppPillTone.accent => (ink.accentSoft, ink.accentText, ink.accentSoft),
      AppPillTone.success => (ink.successSoft, ink.success, ink.successSoft),
      AppPillTone.warning => (ink.warnSoft, ink.warn, ink.warnSoft),
      AppPillTone.danger => (ink.dangerSoft, ink.danger, ink.dangerSoft),
    };
    final base = Theme.of(context).textTheme.labelMedium;
    final style =
        (monospace
                ? base?.copyWith(
                    fontFamily: AppTypeTokens.monospaceFamily,
                    fontSize:
                        (base.fontSize ?? 12) * AppTypeTokens.monospaceScale,
                  )
                : base)
            ?.copyWith(color: foreground);

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: background,
        shape: StadiumBorder(
          side: BorderSide(color: border, width: AppSizeTokens.hairline),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacingTokens.sm + AppSpacingTokens.xs / 2,
          vertical: AppSpacingTokens.xxs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: AppSizeTokens.iconSmall - 4, color: foreground),
              const SizedBox(width: AppSpacingTokens.xs),
            ],
            Flexible(
              child: Text(label, style: style, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ),
    );
  }
}
