import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/router.dart';
import '../../../../core/app_info/app_version.dart';
import '../../../../core/app_info/source_repository.dart';
import '../../../../core/capabilities/capabilities.dart';
import '../../../../core/links/link_opener.dart';
import '../../../../core/store_review/store_review.dart';
import '../../../../core/widgets/app_licence_page.dart';
import '../../../../core/widgets/app_list_group.dart';
import '../../../../core/widgets/app_list_item.dart';
import '../../../../core/widgets/app_tonal_icon.dart';
import '../../../../l10n/generated/app_localizations.dart';

/// Support and about: local app logs, issue tracker, rating the app, source
/// code and licence. The licence page also says that the app is unofficial.
class AboutSettings extends ConsumerWidget {
  const AboutSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final version = ref.watch(appVersionProvider).value;
    final caps = ref.watch(capabilitiesProvider).current;
    final hasListing = ref.watch(hasStoreListingProvider).value ?? false;

    return AppListGroup(
      children: [
        AppListItem(
          leading: const AppListLeading.tonalIcon(
            Icons.receipt_long_outlined,
            tone: AppIconTone.secondary,
          ),
          title: l10n.logsTitle,
          subtitle: l10n.logsSettingsSubtitle,
          trailing: const AppListTrailing.icon(Icons.chevron_right),
          onTap: () => context.push(AppRoutes.logs),
        ),
        AppListItem(
          leading: const AppListLeading.tonalIcon(
            Icons.bug_report_outlined,
            tone: AppIconTone.secondary,
          ),
          title: l10n.aboutReportIssue,
          subtitle: l10n.aboutReportIssueSubtitle,
          trailing: const AppListTrailing.icon(Icons.open_in_new),
          onTap: () => ref
              .read(linkOpenerProvider)
              .open(
                issueReportUri(
                  appVersion: version,
                  instanceVersion: caps?.instanceVersion,
                  instanceType: caps?.instanceType ?? InstanceType.paperlessAi,
                ),
              ),
        ),
        AppListItem(
          leading: const AppListLeading.tonalIcon(
            Icons.star_outline,
            tone: AppIconTone.secondary,
          ),
          title: l10n.aboutRateApp,
          subtitle: hasListing
              ? l10n.aboutRateAppStoreSubtitle
              : l10n.aboutRateAppGitHubSubtitle,
          trailing: const AppListTrailing.icon(Icons.open_in_new),
          onTap: () => hasListing
              ? ref.read(storeReviewProvider).openListing()
              : ref
                    .read(linkOpenerProvider)
                    .open(Uri.parse(sourceRepositoryUrl)),
        ),
        AppListItem(
          leading: const AppListLeading.tonalIcon(
            Icons.code,
            tone: AppIconTone.secondary,
          ),
          title: l10n.aboutSourceCode,
          subtitle: sourceRepositoryUrl,
          trailing: const AppListTrailing.icon(Icons.open_in_new),
          onTap: () =>
              ref.read(linkOpenerProvider).open(Uri.parse(sourceRepositoryUrl)),
        ),
        AppListItem(
          leading: const AppListLeading.tonalIcon(
            Icons.gavel_outlined,
            tone: AppIconTone.secondary,
          ),
          title: l10n.aboutLicence,
          subtitle: l10n.aboutLicenceName,
          trailing: const AppListTrailing.icon(Icons.chevron_right),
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
