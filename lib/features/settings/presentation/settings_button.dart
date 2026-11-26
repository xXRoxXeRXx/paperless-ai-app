import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../l10n/generated/app_localizations.dart';

/// App bar action that opens Settings.
class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key});

  @override
  Widget build(BuildContext context) => AppIconButton(
    icon: Icons.settings_outlined,
    tooltip: AppLocalizations.of(context).settingsTitle,
    onPressed: () => context.push(AppRoutes.settings),
  );
}
