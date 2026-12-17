import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/background/device_state.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/notifications/local_notifications.dart';
import '../../../core/upload/folder_access.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../core/widgets/app_list_group.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_menu_button.dart';
import '../../../core/widgets/app_snack_bar.dart';
import '../../../core/widgets/app_tonal_icon.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'watched_folders_controller.dart';

enum _FolderAction { syncNow, allowMetered, onlyUnmetered, remove }

/// Watched Folders: the active Account's Watched Folders, each with Sync
/// now, its network and Remove, and a row that adds one. Shown only on Android, while
/// connected, and when the Capabilities allow uploads.
class WatchedFolderSettings extends ConsumerWidget {
  const WatchedFolderSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connected =
        ref.watch(connectionControllerProvider).value is Connected;
    final upload = ref.watch(capabilitiesProvider).current?.upload;
    if (!ref.watch(watchedFoldersSupportedProvider) ||
        !connected ||
        upload?.isAvailable != true) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    final folders = ref.watch(watchedFoldersProvider).value ?? const [];

    return AppListGroup(
      children: [
        for (final folder in folders)
          AppListItem(
            leading: const AppListLeading.tonalIcon(
              Icons.folder_outlined,
              tone: AppIconTone.primary,
            ),
            title: folder.name,
            subtitle: _subtitle(context, l10n, folder),
            trailing: AppListTrailing.widget(
              AppActionMenuButton<_FolderAction>(
                tooltip: l10n.watchedFolderActions,
                options: [
                  AppMenuOption(
                    value: _FolderAction.syncNow,
                    label: l10n.watchedFolderSyncNow,
                    icon: Icons.sync,
                  ),
                  if (folder.allowMetered)
                    AppMenuOption(
                      value: _FolderAction.onlyUnmetered,
                      label: l10n.watchedFolderOnlyUnmetered,
                      icon: Icons.wifi,
                    )
                  else
                    AppMenuOption(
                      value: _FolderAction.allowMetered,
                      label: l10n.watchedFolderAllowMetered,
                      icon: Icons.signal_cellular_alt,
                    ),
                  AppMenuOption(
                    value: _FolderAction.remove,
                    label: l10n.watchedFolderRemove,
                    icon: Icons.delete_outline,
                  ),
                ],
                onSelected: (action) => unawaited(switch (action) {
                  _FolderAction.syncNow => _syncNow(context, ref, folder),
                  _FolderAction.allowMetered =>
                    ref
                        .read(watchedFoldersProvider.notifier)
                        .setAllowMetered(folder.id, allow: true),
                  _FolderAction.onlyUnmetered =>
                    ref
                        .read(watchedFoldersProvider.notifier)
                        .setAllowMetered(folder.id, allow: false),
                  _FolderAction.remove => _remove(context, ref, folder),
                }),
              ),
            ),
          ),
        AppListItem(
          leading: const AppListLeading.tonalIcon(
            Icons.create_new_folder_outlined,
            tone: AppIconTone.primary,
          ),
          title: l10n.watchedFolderAdd,
          subtitle: l10n.watchedFolderAddSubtitle,
          onTap: () => unawaited(_add(context, ref)),
        ),
      ],
    );
  }

  static String _subtitle(
    BuildContext context,
    AppLocalizations l10n,
    WatchedFolder folder,
  ) {
    final network = folder.allowMetered
        ? l10n.watchedFolderAnyNetwork
        : l10n.watchedFolderUnmeteredOnly;
    return switch (folder.lastSyncedAt) {
      final at? => l10n.watchedFolderLastSynced(network, _when(context, at)),
      null => l10n.watchedFolderNotSynced(network),
    };
  }

  static String _when(BuildContext context, DateTime at) {
    final material = MaterialLocalizations.of(context);
    final time = material.formatTimeOfDay(
      TimeOfDay.fromDateTime(at),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return '${material.formatShortDate(at)}, $time';
  }

  /// Picks a folder, asks about the files already in it, and watches it.
  static Future<void> _add(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final controller = ref.read(watchedFoldersProvider.notifier);
    final picked = await controller.pick();
    if (picked == null) return;
    if (await controller.isWatched(picked)) {
      showAppSnackBar(messenger, l10n.watchedFolderAlreadyWatched(picked.name));
      return;
    }
    final int count;
    try {
      count = await controller.countFiles(picked);
    } on FolderNotReachable {
      await controller.discard(picked);
      showAppSnackBar(messenger, l10n.watchedFolderNotReachable);
      return;
    }
    var uploadExisting = true;
    if (count > 0) {
      if (!context.mounted) return;
      final choice = await showAppChoiceDialog<bool>(
        context,
        icon: Icons.folder_outlined,
        title: l10n.watchedFolderExistingTitle(picked.name),
        body: l10n.watchedFolderExistingBody(count),
        choices: [
          (l10n.watchedFolderOnlyNew, false),
          (l10n.watchedFolderUploadExisting(count), true),
        ],
      );
      if (choice == null) {
        await controller.discard(picked);
        return;
      }
      uploadExisting = choice;
    }
    final added = await controller.add(picked, uploadExisting: uploadExisting);
    showAppSnackBar(messenger, l10n.watchedFolderAdded(added.name));
    // The upload progress shows as a notification.
    await ref.read(localNotificationsProvider).requestPermission();
    final device = ref.read(deviceStateProvider);
    if (!await device.isBatteryOptimized() || !context.mounted) return;
    final open = await showAppChoiceDialog<bool>(
      context,
      icon: Icons.battery_alert_outlined,
      title: l10n.watchedFolderBatteryTitle,
      body: l10n.watchedFolderBatteryBody,
      choices: [
        (l10n.watchedFolderBatteryLater, false),
        (l10n.watchedFolderBatteryOpen, true),
      ],
    );
    if (open == true) await device.openBatteryOptimizationSettings();
  }

  static Future<void> _syncNow(
    BuildContext context,
    WidgetRef ref,
    WatchedFolder folder,
  ) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final result = await ref
        .read(watchedFoldersProvider.notifier)
        .syncNow(folder.id);
    showAppSnackBar(
      messenger,
      result.unreachable.contains(folder.id)
          ? l10n.watchedFolderNotReachable
          : l10n.watchedFolderQueued(result.queued),
    );
  }

  static Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    WatchedFolder folder,
  ) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showAppConfirmDialog(
      context,
      icon: Icons.folder_off_outlined,
      title: l10n.watchedFolderRemoveTitle(folder.name),
      body: l10n.watchedFolderRemoveBody,
      confirmLabel: l10n.watchedFolderRemove,
    );
    if (!confirmed) return;
    await ref.read(watchedFoldersProvider.notifier).remove(folder.id);
  }
}
