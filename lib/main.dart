import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workmanager/workmanager.dart';

import 'app/app.dart';
import 'app/bundled_licences.dart';
import 'core/instance/device_trust_store.dart';
import 'core/instance/instance_client.dart';
import 'core/logging/app_log.dart';
import 'features/watched_folders/background/watched_folder_callback.dart';

// The entry point of the headless engine behind Android's file picker,
// which starts it by name (ArchiveEngine.kt): only what main.dart reaches
// is compiled in.
export 'features/documents_provider/background/documents_provider_callback.dart'
    show documentsProviderMain;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerBundledLicences();

  final logStore = FileAppLogStore(file: defaultAppLogFile);
  final logger = AppLogger(store: logStore, now: DateTime.now);
  installCrashLogHooks(logger);

  // Watched Folders sync in the background (Android only).
  if (Platform.isAndroid) {
    await Workmanager().initialize(watchedFolderCallbackDispatcher);
  }

  // Read once at start: a CA installed later is trusted after a restart.
  final userCertificates = await const DeviceTrustStoreChannel()
      .userCertificates();
  final httpAdapters = instanceHttpAdapters(
    userCertificates,
    onSkipped: (error) => logger.warning(
      'instance',
      'skipped a certificate (${error.runtimeType})',
    ),
  );

  runApp(
    ProviderScope(
      overrides: [
        appLogStoreProvider.overrideWithValue(logStore),
        appLoggerProvider.overrideWithValue(logger),
        instanceHttpAdapterFactoryProvider.overrideWithValue(httpAdapters),
      ],
      child: const PaperlessAiApp(),
    ),
  );
}
