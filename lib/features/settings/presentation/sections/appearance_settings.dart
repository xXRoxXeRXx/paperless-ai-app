import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/accent_controller.dart';
import '../../../../core/theme/accent_picker.dart';
import '../../../../core/theme/theme_mode_controller.dart';
import '../../../../core/widgets/app_list_group.dart';
import '../../../../core/widgets/app_list_item.dart';
import '../../../../core/widgets/app_tonal_icon.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../appearance_sheet.dart';

/// One row summing up the theme mode and accent in use; it opens the
/// appearance sheet.
class AppearanceSettings extends ConsumerWidget {
  const AppearanceSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final mode = switch (ref.watch(themeModeProvider)) {
      ThemeMode.system => l10n.themeModeSystem,
      ThemeMode.light => l10n.themeModeLight,
      ThemeMode.dark => l10n.themeModeDark,
    };
    final accent = accentName(l10n, ref.watch(accentProvider));
    return AppListGroup(
      children: [
        AppListItem(
          leading: const AppListLeading.tonalIcon(
            Icons.palette_outlined,
            tone: AppIconTone.primary,
          ),
          title: l10n.themeSectionTitle,
          subtitle: l10n.appearanceSummary(mode, accent),
          trailing: const AppListTrailing.icon(Icons.chevron_right),
          onTap: () => showAppearanceSheet(context),
        ),
      ],
    );
  }
}
