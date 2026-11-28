import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import 'accent_controller.dart';
import 'app_theme.dart';
import 'app_tokens.dart';

/// The localised name of an accent preset.
String accentName(AppLocalizations l10n, AppAccent accent) => switch (accent) {
  AppAccent.iris => l10n.accentIris,
  AppAccent.ocean => l10n.accentOcean,
  AppAccent.emerald => l10n.accentEmerald,
  AppAccent.amber => l10n.accentAmber,
  AppAccent.rose => l10n.accentRose,
};

/// Lets the user pick one of the five accent presets, as a row of colour
/// swatches under an "Accent colour" label. Each swatch is announced by
/// the preset's name, so tests and screen readers find it with
/// `find.bySemanticsLabel('Ocean')`.
class AccentPicker extends ConsumerWidget {
  const AccentPicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final selected = ref.watch(accentProvider);
    final select = ref.read(accentControllerProvider.notifier).select;
    final selectedName = accentName(l10n, selected);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Text(l10n.accentLabel, style: textTheme.titleSmall),
            const SizedBox(width: AppSpacingTokens.sm),
            ExcludeSemantics(
              child: Text(
                selectedName,
                style: textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacingTokens.smd),
        Wrap(
          spacing: AppSpacingTokens.sm,
          runSpacing: AppSpacingTokens.sm,
          children: [
            for (final accent in AppAccent.values)
              _Swatch(
                accent: accent,
                label: accentName(l10n, accent),
                selected: accent == selected,
                onTap: () => select(accent),
              ),
          ],
        ),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.accent,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final AppAccent accent;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = context.tokens;
    final colors = accent.of(Theme.of(context).brightness);

    return Semantics(
      label: label,
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: AppSizeTokens.tonalIcon / 2 + AppSpacingTokens.xs,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacingTokens.xs),
          child: AnimatedContainer(
            duration: tokens.motionMedium,
            // Not springy: an overshoot would make the padding negative.
            curve: AppMotionTokens.standard,
            width: AppSizeTokens.tonalIcon,
            height: AppSizeTokens.tonalIcon,
            padding: EdgeInsets.all(selected ? 3 : 0),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? colors.accent : scheme.outlineVariant,
                width: selected ? 2 : 1,
              ),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [colors.accent, colors.accent2],
                ),
              ),
              child: AnimatedScale(
                duration: tokens.motionMedium,
                curve: tokens.springCurve,
                scale: selected ? 1 : 0,
                child: Icon(
                  Icons.check,
                  size: AppSizeTokens.iconSmall,
                  color: colors.onAccent,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
