import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/capabilities/capabilities_text.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_tonal_icon.dart';
import '../../../l10n/generated/app_localizations.dart';

/// The connected Instance as one group of rows: its address, archive
/// mode, Paperless-AI version and user, then a "check again" row for after
/// the key's permissions changed on the Instance. While the details are
/// first detected, or when that failed, a row says so instead.
///
/// The Instance does not tell when a key expires, so no expiry is shown.
class InstanceDetails extends ConsumerWidget {
  const InstanceDetails({super.key});

  static const _tone = AppIconTone.secondary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final url = ref.watch(connectedInstanceUrlProvider) ?? '';
    final state = ref.watch(capabilitiesProvider);
    final failed = state.hasError && !state.isLoading;
    final caps = state.value;

    return AppSegmentedList(
      children: [
        AppListItem(
          leadingIcon: Icons.dns_outlined,
          leadingIconTone: _tone,
          title: l10n.connectionInstance,
          subtitle: url,
          monospaceSubtitle: true,
        ),
        if (failed)
          AppListItem(
            leadingIcon: Icons.error_outline,
            leadingIconTone: AppIconTone.error,
            title: l10n.capabilitiesCheckFailed,
            subtitle: errorText(l10n, state.error),
          )
        else if (caps != null) ...[
          AppListItem(
            leadingIcon: Icons.inventory_2_outlined,
            leadingIconTone: _tone,
            title: l10n.connectionArchiveMode,
            subtitle: archiveModeText(l10n, caps.archiveMode),
          ),
          AppListItem(
            leadingIcon: Icons.tag,
            leadingIconTone: _tone,
            title: l10n.connectionVersion,
            subtitle: caps.instanceVersion,
            monospaceSubtitle: true,
          ),
          if (caps.username case final username?)
            AppListItem(
              leadingIcon: Icons.person_outline,
              leadingIconTone: _tone,
              title: l10n.connectionUser,
              subtitle: username,
            ),
        ] else if (state.isLoading)
          AppListItem(
            leadingIcon: Icons.hourglass_empty,
            leadingIconTone: _tone,
            title: l10n.homeCapabilitiesChecking,
          ),
        AppListItem(
          leadingIcon: Icons.refresh,
          leadingIconTone: _tone,
          title: l10n.capabilitiesCheckAgain,
          enabled: !state.isLoading,
          onTap: () => ref.read(capabilitiesProvider.notifier).recheck(),
        ),
      ],
    );
  }
}
