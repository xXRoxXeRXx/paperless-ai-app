import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/background/device_state.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/logging/log_redaction.dart';
import '../../../core/notifications/local_notifications.dart';
import '../../../core/upload/folder_access.dart';
import '../../../core/upload/upload_library_store.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../core/widgets/app_list_group.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_menu_button.dart';
import '../../../core/widgets/app_option_picker_sheet.dart';
import '../../../core/widgets/app_snack_bar.dart';
import '../../../core/widgets/app_tonal_icon.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../upload/presentation/upload_controller.dart';
import '../../upload/presentation/upload_library_choice.dart';
import 'device_tag_sheet.dart';
import 'watched_folders_controller.dart';

enum _FolderAction {
  syncNow,
  grantAccess,
  allowMetered,
  onlyUnmetered,
  library,
  deviceTag,
  remove,
}

/// Watched Folders: the active Account's Watched Folders, each with its
/// state, last sync, waiting files, Library and device tag, a switch that
/// pauses it, and Sync now, its network, Library (where the upload Library
/// is offered, see [offersUploadLibrary]), Device tag, Grant folder access
/// again and Remove; then a row that adds one. Shown only on Android and while connected; the add row only
/// when the Capabilities allow uploads, the folders also when they no
/// longer do, so their state shows.
class WatchedFolderSettings extends ConsumerWidget {
  const WatchedFolderSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connected =
        ref.watch(connectionControllerProvider).value is Connected;
    final caps = ref.watch(capabilitiesProvider).current;
    final canUpload = caps?.upload.isAvailable == true;
    final accountLibrary = ref.watch(uploadLibraryProvider).value;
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
            subtitle: _subtitle(
              context,
              l10n,
              folder,
              waiting[folder.id] ?? 0,
              library: switch (caps) {
                final caps? when offersUploadLibrary(caps, folder.library) =>
                  uploadLibraryLabel(
                    l10n,
                    caps,
                    folder.library ?? accountLibrary,
                  ),
                _ => null,
              },
            ),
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
                          _orTell(
                            context,
                            ref,
                            () => ref
                                .read(watchedFoldersProvider.notifier)
                                .setPaused(folder.id, paused: !on),
                          ),
                        ),
                      ),
                    ),
                  _actions(context, ref, l10n, folder, caps, accountLibrary),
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
            onTap: () =>
                unawaited(_orTell(context, ref, () => _add(context, ref))),
          ),
      ],
    );
  }

  Widget _actions(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    WatchedFolder folder,
    Capabilities? caps,
    UploadLibrary? accountLibrary,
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
      if (caps != null && offersUploadLibrary(caps, folder.library))
        AppMenuOption(
          value: _FolderAction.library,
          label: l10n.watchedFolderLibraryMenu,
          icon: Icons.folder_copy_outlined,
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
    onSelected: (action) => unawaited(
      _orTell(
        context,
        ref,
        () => switch (action) {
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
          _FolderAction.library => _chooseLibrary(
            context,
            ref,
            folder,
            caps!,
            accountLibrary,
          ),
          _FolderAction.deviceTag => _editDeviceTag(context, ref, folder),
          _FolderAction.remove => _remove(context, ref, folder),
        },
      ),
    ),
  );

  /// Runs [action]; when it fails, such as because the device storage is
  /// full, tells the user.
  static Future<void> _orTell(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function() action,
  ) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final logger = ref.read(appLoggerProvider);
    try {
      await action();
    } on Object catch (error) {
      unawaited(
        logger.warning(
          'watched_folders',
          'A Watched Folder action failed',
          detail: describeErrorForLog(error),
        ),
      );
      showAppSnackBar(
        messenger,
        error is InstanceError
            ? instanceErrorText(l10n, error)
            : l10n.watchedFolderActionFailed,
      );
    }
  }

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
    int waiting, {
    String? library,
  }) {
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
      if (library != null) l10n.watchedFolderLibrary(library),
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
    final logger = ref.read(appLoggerProvider);
    final picked = await controller.pick();
    if (picked == null) return;
    if (await controller.isWatched(picked)) {
      showAppSnackBar(messenger, l10n.watchedFolderAlreadyWatched(picked.name));
      return;
    }
    void notReachable(FolderNotReachable error) {
      if (error.cause case final cause?) {
        unawaited(
          logger.warning(
            'watched_folders',
            'Failed to list a picked folder',
            detail: describeErrorForLog(cause),
          ),
        );
      }
      showAppSnackBar(messenger, l10n.watchedFolderNotReachable);
    }

    final int count;
    try {
      count = await controller.countFiles(picked);
    } on FolderNotReachable catch (error) {
      await controller.discard(picked);
      notReachable(error);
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
    final WatchedFolder added;
    try {
      added = await controller.add(
        picked,
        uploadExisting: uploadExisting,
        deviceTag: setup.tag,
      );
    } on FolderNotReachable catch (error) {
      notReachable(error);
      return;
    }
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

  /// Lets the user choose the Library of [folder]: As in the Account
  /// (naming the Account's upload Library), or one of the Libraries they
  /// may upload to, and keeps it. A Library no longer available stays
  /// listed while chosen, but cannot be chosen again.
  static Future<void> _chooseLibrary(
    BuildContext context,
    WidgetRef ref,
    WatchedFolder folder,
    Capabilities caps,
    UploadLibrary? accountLibrary,
  ) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    // A label for each Library; Libraries sharing a name are told apart
    // by number, so each can be chosen.
    final byLabel = <String, UploadLibrary>{};
    final labelOf = <int, String>{};
    for (final l in caps.uploadLibraries) {
      var label = l.name;
      for (var n = 2; byLabel.containsKey(label); n++) {
        label = l10n.watchedFolderLibraryNumbered(l.name, n);
      }
      byLabel[label] = UploadLibrary(id: l.id, name: l.name);
      labelOf[l.id] = label;
    }
    final own = folder.library;
    final ownLabel = own == null
        ? null
        : labelOf[own.id] ?? l10n.uploadLibraryUnavailable(own.name);
    final picked = await showAppBottomSheet<Set<String>>(
      context,
      builder: (context, scroll) => AppOptionPickerSheet(
        title: l10n.watchedFolderLibraryTitle(folder.name),
        searchHint: l10n.watchedFolderLibrarySearch,
        options: [
          ...byLabel.keys,
          if (ownLabel != null && !byLabel.containsKey(ownLabel)) ownLabel,
        ],
        selected: {?ownLabel},
        noneLabel: l10n.watchedFolderLibraryAccount(
          uploadLibraryLabel(l10n, caps, accountLibrary),
        ),
        scroll: scroll,
      ),
    );
    if (picked == null) return;
    final chosen = picked.isEmpty ? null : byLabel[picked.single];
    // The one no longer available, picked again: nothing changes.
    if (picked.isNotEmpty && chosen == null) return;
    if (chosen?.id == own?.id) return;
    await ref
        .read(watchedFoldersProvider.notifier)
        .setLibrary(folder.id, chosen);
    showAppSnackBar(messenger, switch (chosen) {
      final library? => l10n.watchedFolderLibrarySet(folder.name, library.name),
      null => l10n.watchedFolderLibraryFollowsAccount(folder.name),
    });
  }

  static Future<void> _syncNow(
    BuildContext context,
    WidgetRef ref,
    WatchedFolder folder,
  ) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final controller = ref.read(watchedFoldersProvider.notifier);
    final result = await controller.syncNow(folder.id);
    // New files were found but left for the Account's next sync: "No new
    // files" would be wrong, and the user is in another Account by now.
    if (result.accountLeft) return;
    final held =
        result.queued > 0 && await controller.waitsForUnmetered(folder.id);
    showAppSnackBar(
      messenger,
      result.unreachable.contains(folder.id)
          ? l10n.watchedFolderNotReachable
          : held
          ? l10n.watchedFolderQueuedForUnmetered(result.queued)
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
