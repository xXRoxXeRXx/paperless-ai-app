import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workmanager/workmanager.dart';

import '../../../core/background/background_scheduler.dart';
import '../../../core/instance/device_trust_store.dart';
import '../../../core/instance/instance_client.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/logging/log_redaction.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'watched_folder_run.dart';

/// Where WorkManager starts the background isolate: runs one
/// [WatchedFolderRun] with the device's stores, folders and Instances.
@pragma('vm:entry-point')
void watchedFolderCallbackDispatcher() {
  Workmanager().executeTask((task, _) async {
    if (task != WorkmanagerScheduler.task) return true;
    WidgetsFlutterBinding.ensureInitialized();
    final logStore = FileAppLogStore(file: defaultAppLogFile);
    final logger = AppLogger(store: logStore, now: DateTime.now);
    final userCertificates = await const DeviceTrustStoreChannel()
        .userCertificates();
    final container = ProviderContainer(
      overrides: [
        appLogStoreProvider.overrideWithValue(logStore),
        appLoggerProvider.overrideWithValue(logger),
        instanceHttpAdapterFactoryProvider.overrideWithValue(
          instanceHttpAdapters(userCertificates),
        ),
      ],
    );
    try {
      await WatchedFolderRun(
        container,
        l10n: lookupAppLocalizations(_deviceLocale()),
      ).run();
    } on Object catch (error) {
      await logger.warning(
        'watched-folders',
        'Background run failed',
        detail: describeErrorForLog(error),
      );
    } finally {
      container.dispose();
    }
    // The next periodic run tries again; a failure would only make
    // WorkManager retry sooner.
    return true;
  });
}

/// The device language when the app has it; English otherwise.
Locale _deviceLocale() {
  final device = PlatformDispatcher.instance.locale;
  for (final supported in AppLocalizations.supportedLocales) {
    if (supported.languageCode == device.languageCode) return supported;
  }
  return const Locale('en');
}
