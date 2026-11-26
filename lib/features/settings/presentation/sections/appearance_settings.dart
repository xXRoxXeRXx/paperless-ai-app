import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../core/theme/accent_picker.dart';
import '../../../../core/theme/theme_mode_selector.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../settings_section.dart';

/// The theme and accent choices and the way to the theme preview.
class AppearanceSettings extends StatelessWidget {
  const AppearanceSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SettingsSection(
      title: l10n.themeSectionTitle,
      children: [
        const ThemeModeSelector(),
        const AccentPicker(),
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
