import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import 'accent_controller.dart';
import 'app_spring.dart';
import 'app_theme.dart';
import 'app_tokens.dart';

/// The localised name of an accent choice.
String accentName(AppLocalizations l10n, AppAccent accent) => switch (accent) {
  AppAccent.system => l10n.accentSystem,
  AppAccent.indigo => l10n.accentIndigo,
  AppAccent.iris => l10n.accentIris,
  AppAccent.ocean => l10n.accentOcean,
  AppAccent.emerald => l10n.accentEmerald,
  AppAccent.amber => l10n.accentAmber,
  AppAccent.rose => l10n.accentRose,
};

/// Lets the user pick System (dynamic colour) or one of the six fixed seed
/// presets, as a row of colour swatches under an "Accent colour" label. Each
/// swatch is announced by the choice's name, so tests and screen readers find
/// it with `find.bySemanticsLabel('Ocean')`.
class AccentPicker extends ConsumerWidget {
  const AccentPicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final selected = ref.watch(accentProvider);
    final systemSeed = ref.watch(resolvedSystemSeedProvider);
    final select = ref.read(accentControllerProvider.notifier).select;
    final selectedName = accentName(l10n, selected);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: AppSpacingTokens.sm,
          runSpacing: AppSpacingTokens.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(l10n.accentLabel, style: textTheme.titleSmall),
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
                systemSeed: systemSeed,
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
    required this.systemSeed,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final AppAccent accent;
  final Color? systemSeed;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final preview = AppTheme.colorScheme(
      Theme.of(context).brightness,
      accent,
      systemSeed: systemSeed,
    );
    final showSystemGlyph = accent == AppAccent.system && !selected;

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
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : AppMotionTokens.medium,
            // No spring: an overshoot would make the padding negative.
            curve: AppMotionTokens.standard,
            width: AppSizeTokens.tonalIcon,
            height: AppSizeTokens.tonalIcon,
            padding: EdgeInsets.all(selected ? 3 : 0),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? preview.primary : scheme.outlineVariant,
                width: selected ? 2 : 1,
              ),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: preview.primary,
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (showSystemGlyph)
                    Icon(
                      Icons.auto_awesome,
                      size: AppSizeTokens.iconSmall,
                      color: preview.onPrimary,
                    ),
                  AppSpringBuilder(
                    target: selected ? 1 : 0,
                    // Going, it must not bounce back into sight.
                    spring: selected
                        ? AppMotionTokens.fastSpatial
                        : AppMotionTokens.fastEffects,
                    builder: (context, scale) => Transform.scale(
                      scale: math.max(0, scale),
                      child: Icon(
                        Icons.check,
                        size: AppSizeTokens.iconSmall,
                        color: preview.onPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
