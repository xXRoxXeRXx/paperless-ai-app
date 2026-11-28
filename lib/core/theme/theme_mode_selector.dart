import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import '../widgets/app_button_group.dart';
import 'theme_mode_controller.dart';

/// Lets the user pick system, light or dark theme using a Material 3
/// Expressive connected button group.
class ThemeModeSelector extends ConsumerWidget {
  const ThemeModeSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);

    return AppButtonGroup<ThemeMode>(
      options: [
        AppButtonGroupOption(
          value: ThemeMode.system,
          label: l10n.themeModeSystem,
        ),
        AppButtonGroupOption(
          value: ThemeMode.light,
          label: l10n.themeModeLight,
        ),
        AppButtonGroupOption(
          value: ThemeMode.dark,
          label: l10n.themeModeDark,
        ),
      ],
      selected: ref.watch(themeModeProvider),
      onChanged: ref.read(themeModeControllerProvider.notifier).select,
    );
  }
}
