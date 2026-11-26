import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/app_info/app_version.dart';
import '../../../../core/app_info/source_repository.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_licence_page.dart';
import '../../../../core/widgets/app_list_item.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../settings_section.dart';

/// About the app: that it is unofficial, its version, its source code and
/// its licence.
class AboutSettings extends ConsumerWidget {
  const AboutSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final version = ref.watch(appVersionProvider).value;

    return SettingsSection(
      title: l10n.aboutSectionTitle,
      children: [
        AppCard(
          padded: false,
          child: Column(
            children: [
              AppListItem(
                leadingIcon: Icons.info_outline,
                title: l10n.aboutUnofficialTitle,
                subtitle: l10n.aboutUnofficialBody,
                isThreeLine: true,
              ),
              AppListItem(
                leadingIcon: Icons.tag,
                title: l10n.aboutVersion,
                subtitle: version,
              ),
              AppListItem(
                leadingIcon: Icons.code,
                title: l10n.aboutSourceCode,
                subtitle: sourceRepositoryUrl,
                trailingIcon: Icons.copy,
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  await Clipboard.setData(
                    const ClipboardData(text: sourceRepositoryUrl),
                  );
                  messenger.showSnackBar(
                    SnackBar(content: Text(l10n.aboutLinkCopied)),
                  );
                },
              ),
              AppListItem(
                leadingIcon: Icons.gavel_outlined,
                title: l10n.aboutLicence,
                subtitle: l10n.aboutLicenceName,
                trailingIcon: Icons.chevron_right,
                // Also lists the licences of the packages the app uses.
                onTap: () => showAppLicencePage(
                  context,
                  applicationName: l10n.appTitle,
                  applicationVersion: version,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
