import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../appearance_sheet.dart';
import '../settings_section.dart';

/// The theme and accent choices and the way to the theme preview, the same
/// controls as the appearance sheet of the Start screen.
class AppearanceSettings extends StatelessWidget {
  const AppearanceSettings({super.key});

  @override
  Widget build(BuildContext context) => SettingsSection(
    title: AppLocalizations.of(context).themeSectionTitle,
    children: [
      AppCard(
        child: AppearanceControls(
          onPreview: () => context.push(AppRoutes.themeSample),
        ),
      ),
    ],
  );
}
