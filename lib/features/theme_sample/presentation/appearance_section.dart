import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/theme_mode_selector.dart';
import '../../../core/widgets/app_button.dart';
import '../../../l10n/generated/app_localizations.dart';

/// The theme choice and the way to the theme preview, shown at the end of
/// the start and home screens.
class AppearanceSection extends StatelessWidget {
  const AppearanceSection({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.themeSectionTitle,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacingTokens.sm),
        const ThemeModeSelector(),
        const SizedBox(height: AppSpacingTokens.sm),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppButton(
            label: l10n.themeSampleOpen,
            icon: Icons.palette_outlined,
            style: AppButtonStyle.text,
            onPressed: () => context.push(AppRoutes.themeSample),
          ),
        ),
      ],
    );
  }
}
