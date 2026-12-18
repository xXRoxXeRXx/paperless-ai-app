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
import '../../upload/presentation/upload_controller.dart';
import 'device_tag_sheet.dart';
import 'watched_folders_controller.dart';

enum _FolderAction {
  syncNow,
  grantAccess,
  allowMetered,
  onlyUnmetered,
  deviceTag,
  remove,
}

/// Watched Folders: the active Account's Watched Folders, each with its
/// state, last sync, waiting files and device tag, a switch that pauses
/// it, and Sync now, its network, Device tag, Grant folder access again and
/// Remove; then a row that adds one. Shown only on Android and while connected; the add row only
/// when the Capabilities allow uploads, the folders also when they no
/// longer do, so their state shows.
class WatchedFolderSettings extends ConsumerWidget {
  const WatchedFolderSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connected =
        ref.watch(connectionControllerProvider).value is Connected;
    final canUpload =
        ref.watch(capabilitiesProvider).current?.upload.isAvailable == true;
    if (!ref.watch(watchedFoldersSupportedProvider) || !connected) {
      return const SizedBox.shrink();
    }
    final folders = ref.watch(watchedFoldersProvider).value ?? const [];
    if (!canUpload && folders.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final waiting = _waitingByFolder(ref.watch(uploadControllerProvider).items);

    return AppListGroup(
      children: [
        for (final folder in folders)
          AppListItem(
            leading: AppListLeading.tonalIcon(
              folder.problem == WatchedFolderProblem.notReachable
                  ? Icons.folder_off_outlined
                  : Icons.folder_outlined,
              tone: folder.active ? AppIconTone.primary : AppIconTone.secondary,
            ),
            title: folder.name,
            subtitle: _subtitle(context, l10n, folder, waiting[folder.id] ?? 0),
            trailing: AppListTrailing.widget(
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (folder.problem != WatchedFolderProblem.notReachable)
                    Tooltip(
                      message: l10n.watchedFolderSyncSwitch,
                      child: Switch(
                        value: folder.active,
                        onChanged: (on) => unawaited(
                          ref
                              .read(watchedFoldersProvider.notifier)
                              .setPaused(folder.id, paused: !on),
                        ),
                      ),
                    ),
                  _actions(context, ref, l10n, folder),
                ],
              ),
            ),
          ),
        if (canUpload)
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

  Widget _actions(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    WatchedFolder folder,
  ) => AppActionMenuButton<_FolderAction>(
    tooltip: l10n.watchedFolderActions,
    options: [
      if (folder.problem == WatchedFolderProblem.notReachable)
        AppMenuOption(
          value: _FolderAction.grantAccess,
          label: l10n.watchedFolderGrantAccess,
          icon: Icons.folder_open_outlined,
        ),
      if (folder.active)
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
        value: _FolderAction.deviceTag,
        label: l10n.watchedFolderDeviceTagMenu,
        icon: Icons.sell_outlined,
      ),
      AppMenuOption(
        value: _FolderAction.remove,
        label: l10n.watchedFolderRemove,
        icon: Icons.delete_outline,
      ),
    ],
    onSelected: (action) => unawaited(switch (action) {
      _FolderAction.syncNow => _syncNow(context, ref, folder),
      _FolderAction.grantAccess => _grantAccess(context, ref, folder),
      _FolderAction.allowMetered =>
        ref
            .read(watchedFoldersProvider.notifier)
            .setAllowMetered(folder.id, allow: true),
      _FolderAction.onlyUnmetered =>
        ref
            .read(watchedFoldersProvider.notifier)
            .setAllowMetered(folder.id, allow: false),
      _FolderAction.deviceTag => _editDeviceTag(context, ref, folder),
      _FolderAction.remove => _remove(context, ref, folder),
    }),
  );

  /// Files from each Watched Folder on their way to the Instance
  /// ([UploadStage.isUnsent]); a failed one shows in the upload list.
  static Map<String, int> _waitingByFolder(List<UploadItem> items) {
    final counts = <String, int>{};
    for (final item in items) {
      final origin = item.origin;
      if (origin == null || !item.stage.isUnsent) continue;
      counts[origin.folderId] = (counts[origin.folderId] ?? 0) + 1;
    }
    return counts;
  }

  static String _subtitle(
    BuildContext context,
    AppLocalizations l10n,
    WatchedFolder folder,
    int waiting,
  ) {
    final state = switch ((folder.problem, folder.paused)) {
      (WatchedFolderProblem.notReachable, _) =>
        l10n.watchedFolderStateNotReachable,
      (WatchedFolderProblem.uploadNotAllowed, _) =>
        l10n.watchedFolderStateUploadNotAllowed,
      (WatchedFolderProblem.credentialRejected, _) =>
        l10n.watchedFolderStateCredentialRejected,
      (null, true) => l10n.watchedFolderStatePaused,
      (null, false) => l10n.watchedFolderStateWatching,
    };
    final network = folder.allowMetered
        ? l10n.watchedFolderAnyNetwork
        : l10n.watchedFolderUnmeteredOnly;
    final lastRun = switch (folder.lastSyncedAt) {
      final at? => l10n.watchedFolderSyncedAt(_when(context, at)),
      null => l10n.watchedFolderNeverSynced,
    };
    final tag = switch (folder.deviceTag) {
      DeviceTag(:final name, missing: true) => l10n.watchedFolderTagMissing(
        name,
      ),
      DeviceTag(:final name) => l10n.watchedFolderTagged(name),
      null => null,
    };
    return [
      state,
      network,
      lastRun,
      if (waiting > 0) l10n.watchedFolderWaitingFiles(waiting),
      ?tag,
    ].reduce(l10n.watchedFolderJoin);
  }

  static String _when(BuildContext context, DateTime at) {
    final material = MaterialLocalizations.of(context);
    final time = material.formatTimeOfDay(
      TimeOfDay.fromDateTime(at),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return '${material.formatShortDate(at)}, $time';
  }

  /// Whether adding a folder is under way: a second tap meanwhile would
  /// open a second picker and ask for permissions twice at once.
  static bool _adding = false;

  /// Picks a folder, asks about the files already in it and about the
  /// device tag, and watches it. Does nothing while adding is under way.
  static Future<void> _add(BuildContext context, WidgetRef ref) async {
    if (_adding) return;
    _adding = true;
    try {
      await _addFolder(context, ref);
    } finally {
      _adding = false;
    }
  }

  static Future<void> _addFolder(BuildContext context, WidgetRef ref) async {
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
    final suggested = await ref
        .read(watchedFoldersProvider.notifier)
        .suggestedDeviceTagName();
    if (!context.mounted) return;
    final setup = await showDeviceTagSheet(
      context,
      folderName: picked.name,
      suggestedName: suggested,
      adding: true,
    );
    if (setup == null) {
      await controller.discard(picked);
      return;
    }
    final added = await controller.add(
      picked,
      uploadExisting: uploadExisting,
      deviceTag: setup.tag,
    );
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

  /// Opens the device tag sheet for [folder] and keeps what the user
  /// chose.
  static Future<void> _editDeviceTag(
    BuildContext context,
    WidgetRef ref,
    WatchedFolder folder,
  ) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final suggested = await ref
        .read(watchedFoldersProvider.notifier)
        .suggestedDeviceTagName();
    if (!context.mounted) return;
    final choice = await showDeviceTagSheet(
      context,
      folderName: folder.name,
      suggestedName: suggested,
      current: folder.deviceTag,
    );
    if (choice == null || choice.tag == folder.deviceTag) return;
    await ref
        .read(watchedFoldersProvider.notifier)
        .setDeviceTag(folder.id, choice.tag);
    showAppSnackBar(messenger, switch (choice.tag) {
      final tag? => l10n.watchedFolderTagOn(folder.name, tag.name),
      null => l10n.watchedFolderTagOff(folder.name),
    });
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

  static Future<void> _grantAccess(
    BuildContext context,
    WidgetRef ref,
    WatchedFolder folder,
  ) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final granted = await ref
        .read(watchedFoldersProvider.notifier)
        .grantAccessAgain(folder);
    if (granted == null) return;
    showAppSnackBar(
      messenger,
      granted
          ? l10n.watchedFolderAccessRestored(folder.name)
          : l10n.watchedFolderPickSameFolder(folder.name),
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
