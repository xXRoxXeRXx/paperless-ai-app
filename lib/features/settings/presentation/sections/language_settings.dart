import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/locale/app_language.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_list_item.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../settings_section.dart';

/// The language choice: the system language, German or English.
class LanguageSettings extends ConsumerWidget {
  const LanguageSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final selected =
        ref.watch(appLanguageControllerProvider).value ?? AppLanguage.system;
    final controller = ref.read(appLanguageControllerProvider.notifier);
    // Each language is named in itself, so it is found whatever the app
    // speaks right now.
    final names = {
      AppLanguage.system: l10n.languageSystem,
      AppLanguage.german: 'Deutsch',
      AppLanguage.english: 'English',
    };
    return SettingsSection(
      title: l10n.languageSectionTitle,
      children: [
        AppCard(
          padded: false,
          child: Column(
            children: [
              for (final language in AppLanguage.values)
                AppListItem(
                  leadingIcon: language == selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  title: names[language]!,
                  onTap: () => controller.select(language),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
