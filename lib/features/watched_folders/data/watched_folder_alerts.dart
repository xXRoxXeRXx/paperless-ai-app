import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/lock/app_lock_settings.dart';
import '../../../core/notifications/local_notifications.dart';
import '../../../core/preferences/preference_store.dart';
import '../../../core/upload/watched_folder_store.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Tells the user that Watched Folders stopped syncing: once when it
/// happens, never once per run.
abstract interface class WatchedFolderAlerts {
  /// [folder] can no longer be read.
  Future<void> notReachable(WatchedFolder folder);

  /// The Watched Folders of the Account [accountId] were paused for
  /// [problem]: [WatchedFolderProblem.credentialRejected] or
  /// [WatchedFolderProblem.uploadNotAllowed].
  Future<void> paused(String accountId, WatchedFolderProblem problem);
}

/// [WatchedFolderAlerts] as local notifications in their own channel.
/// While the app lock is on, they name no folder; they never name a file.
class NotificationWatchedFolderAlerts implements WatchedFolderAlerts {
  NotificationWatchedFolderAlerts(
    this._notifications,
    this._l10n, {
    required this._appLockOn,
  });

  final LocalNotifications _notifications;
  final AppLocalizations _l10n;
  final Future<bool> Function() _appLockOn;

  /// Above the upload progress notification's id; one per folder or
  /// Account, so a newer alert replaces an older one of the same thing.
  static const _notReachableIds = 0x7fff1000;
  static const _pausedIds = 0x7fff2000;

  static int _idOf(int base, String key) => base + (key.hashCode & 0xfff);

  @override
  Future<void> notReachable(WatchedFolder folder) async {
    final locked = await _appLockOn();
    await _notifications.showWatchedFolderAlert(
      id: _idOf(_notReachableIds, folder.id),
      channelName: _l10n.watchedFolderAlertChannel,
      title: _l10n.watchedFolderNotReachableTitle,
      body: locked
          ? _l10n.watchedFolderNotReachableBodyLocked
          : _l10n.watchedFolderNotReachableBody(folder.name),
    );
  }

  @override
  Future<void> paused(String accountId, WatchedFolderProblem problem) =>
      _notifications.showWatchedFolderAlert(
        id: _idOf(_pausedIds, accountId),
        channelName: _l10n.watchedFolderAlertChannel,
        title: _l10n.watchedFolderPausedTitle,
        body: switch (problem) {
          WatchedFolderProblem.credentialRejected =>
            _l10n.watchedFolderPausedCredentialBody,
          WatchedFolderProblem.uploadNotAllowed =>
            _l10n.watchedFolderPausedUploadBody,
          // Told per folder, by notReachable.
          WatchedFolderProblem.notReachable => throw ArgumentError.value(
            problem,
            'problem',
            'not an Account problem',
          ),
        },
      );
}

/// The device language when the app has it; English otherwise. For text
/// shown outside the app's widgets, such as notifications.
Locale deviceAppLocale() {
  final device = PlatformDispatcher.instance.locale;
  for (final supported in AppLocalizations.supportedLocales) {
    if (supported.languageCode == device.languageCode) return supported;
  }
  return const Locale('en');
}

/// The app's [WatchedFolderAlerts], in the device language, reading the
/// app lock choice when it alerts.
final watchedFolderAlertsProvider = Provider<WatchedFolderAlerts>(
  (ref) => NotificationWatchedFolderAlerts(
    ref.watch(localNotificationsProvider),
    lookupAppLocalizations(deviceAppLocale()),
    appLockOn: () async =>
        (await AppLockSettings.read(ref.read(preferenceStoreProvider))).enabled,
  ),
);
