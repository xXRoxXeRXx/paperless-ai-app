import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/app_info/app_version.dart';
import '../../../../core/app_info/source_repository.dart';
import '../../../../core/links/link_opener.dart';
import '../../../../core/widgets/app_licence_page.dart';
import '../../../../core/widgets/app_list_item.dart';
import '../../../../core/widgets/app_tonal_icon.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../settings_group.dart';

/// About the app: its version, its source code and its licence. The
/// licence page also says that the app is unofficial.
class AboutSettings extends ConsumerWidget {
  const AboutSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final version = ref.watch(appVersionProvider).value;

    return SettingsGroup(
      children: [
        AppListItem(
          leadingIcon: Icons.tag,
          leadingIconTone: AppIconTone.secondary,
          title: l10n.aboutVersion,
          subtitle: version,
        ),
        AppListItem(
          leadingIcon: Icons.code,
          leadingIconTone: AppIconTone.secondary,
          title: l10n.aboutSourceCode,
          subtitle: sourceRepositoryUrl,
          trailingIcon: Icons.open_in_new,
          onTap: () =>
              ref.read(linkOpenerProvider).open(Uri.parse(sourceRepositoryUrl)),
        ),
        AppListItem(
          leadingIcon: Icons.gavel_outlined,
          leadingIconTone: AppIconTone.secondary,
          title: l10n.aboutLicence,
          subtitle: l10n.aboutLicenceName,
          trailingIcon: Icons.chevron_right,
          // Also lists the licences of the packages the app uses.
          onTap: () => showAppLicencePage(
            context,
            applicationName: l10n.appTitle,
            applicationVersion: version,
            applicationLegalese: l10n.aboutUnofficialBody,
          ),
        ),
      ],
    );
  }
}
