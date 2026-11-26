import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/generated/app_localizations.dart';
import '../widgets/app_segmented_choice.dart';
import 'theme_mode_controller.dart';

/// Lets the user pick system, light or dark theme.
class ThemeModeSelector extends ConsumerWidget {
  const ThemeModeSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);

    return AppSegmentedChoice<ThemeMode>(
      options: [
        AppChoiceOption(
          value: ThemeMode.system,
          label: l10n.themeModeSystem,
          icon: Icons.brightness_auto_outlined,
        ),
        AppChoiceOption(
          value: ThemeMode.light,
          label: l10n.themeModeLight,
          icon: Icons.light_mode_outlined,
        ),
        AppChoiceOption(
          value: ThemeMode.dark,
          label: l10n.themeModeDark,
          icon: Icons.dark_mode_outlined,
        ),
      ],
      selected: ref.watch(themeModeControllerProvider),
      onChanged: ref.read(themeModeControllerProvider.notifier).select,
    );
  }
}
