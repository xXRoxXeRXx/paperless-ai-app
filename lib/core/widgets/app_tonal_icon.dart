import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// The colour role of an [AppTonalIcon]: which container colour fills its
/// circle and which on-container colour draws the icon.
enum AppIconTone { primary, secondary, tertiary, error }

/// An icon in a filled circle of a tonal colour, as leading element of a
/// list row (like Android's Settings app). The circle takes the tone's
/// container colour, the icon its on-container colour.
class AppTonalIcon extends StatelessWidget {
  const AppTonalIcon(this.icon, {super.key, required this.tone});

  final IconData icon;
  final AppIconTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (fill, ink) = switch (tone) {
      AppIconTone.primary => (
        colors.primaryContainer,
        colors.onPrimaryContainer,
      ),
      AppIconTone.secondary => (
        colors.secondaryContainer,
        colors.onSecondaryContainer,
      ),
      AppIconTone.tertiary => (
        colors.tertiaryContainer,
        colors.onTertiaryContainer,
      ),
      AppIconTone.error => (colors.errorContainer, colors.onErrorContainer),
    };
    return SizedBox.square(
      dimension: AppSizeTokens.tonalIcon,
      child: DecoratedBox(
        decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
        child: Center(
          child: Icon(icon, size: AppSizeTokens.icon, color: ink),
        ),
      ),
    );
  }
}
