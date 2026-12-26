import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/instance/device_trust_store.dart';
import '../../../core/instance/instance_client.dart';
import '../../../core/logging/app_log.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../watched_folders/data/watched_folder_alerts.dart'
    show deviceAppLocale;
import '../data/archive_browser.dart';
import 'archive_channel.dart';

/// Where the headless engine behind Android's file picker starts
/// (ArchiveEngine.kt): answers the `DocumentsProvider` until the engine is
/// let go of. `main.dart` exports it, or it would not be compiled in.
@pragma('vm:entry-point')
Future<void> documentsProviderMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  final logStore = FileAppLogStore(file: defaultAppLogFile);
  final userCertificates = await const DeviceTrustStoreChannel()
      .userCertificates();
  final container = ProviderContainer(
    overrides: [
      appLogStoreProvider.overrideWithValue(logStore),
      appLoggerProvider.overrideWithValue(
        AppLogger(store: logStore, now: DateTime.now),
      ),
      instanceHttpAdapterFactoryProvider.overrideWithValue(
        instanceHttpAdapters(userCertificates),
      ),
    ],
  );
  final l10n = lookupAppLocalizations(deviceAppLocale());
  final channel = ArchiveChannel(
    ArchiveBrowser(container, l10n: l10n),
    l10n: l10n,
  );
  await channel.cleanUp();
  ArchiveChannel.channel.setMethodCallHandler(channel.handle);
  await ArchiveChannel.channel.invokeMethod<void>('ready');
}
