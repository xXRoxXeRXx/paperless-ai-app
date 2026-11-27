import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// Colour role of an [AppPill].
enum AppPillTone {
  /// Hairline border on the surface, muted text: version numbers, counts.
  neutral,

  /// Soft accent tint with accent text: tags, active modes, AI highlights.
  accent,

  /// Status text on the surface, framed by a hairline in the status colour.
  success,
  warning,
  danger,
}

/// A small, fully rounded label, such as a tag, a version or a status.
/// Feature code uses this wrapper, never Material's [Chip] for static
/// labels.
///
/// Legacy: the older Ink look, kept only for screens not yet migrated
/// (`docs/design.md`, "Not yet migrated"). Material 3 has no static
/// pills; new code shows such details as text or chips on detail screens.
class AppPill extends StatelessWidget {
  const AppPill({
    super.key,
    required this.label,
    this.icon,
    this.tone = AppPillTone.neutral,
    this.monospace = false,
    this.dotColor,
  });

  final String label;
  final IconData? icon;
  final AppPillTone tone;

  /// Sets the label in Roboto Mono, for technical values such as versions.
  final bool monospace;

  /// A small dot before the label in a colour of the data, such as a
  /// tag's own colour. It only decorates: the label keeps the tone's
  /// readable text colour. Replaces [icon].
  final Color? dotColor;

  static Color _edge(Color status) => status.withValues(alpha: 0.4);

  @override
  Widget build(BuildContext context) {
    final ink = context.ink;
    final (background, foreground, border) = switch (tone) {
      AppPillTone.neutral => (ink.surface, ink.muted, ink.border),
      AppPillTone.accent => (ink.accentSoft, ink.accentText, ink.accentSoft),
      // Status text on the plain surface: on the soft status tints it
      // would fall below 4.5:1 contrast.
      AppPillTone.success => (ink.surface, ink.success, _edge(ink.success)),
      AppPillTone.warning => (ink.surface, ink.warn, _edge(ink.warn)),
      AppPillTone.danger => (ink.surface, ink.danger, _edge(ink.danger)),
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
            if (dotColor != null) ...[
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: dotColor,
                  shape: CircleBorder(
                    side: BorderSide(
                      color: ink.borderStrong,
                      width: AppSizeTokens.hairline,
                    ),
                  ),
                ),
                child: const SizedBox.square(dimension: AppSpacingTokens.sm),
              ),
              const SizedBox(width: AppSpacingTokens.xs),
            ] else if (icon != null) ...[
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
