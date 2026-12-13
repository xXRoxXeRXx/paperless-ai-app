import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/bundled_licences.dart';
import 'core/instance/device_trust_store.dart';
import 'core/instance/instance_client.dart';
import 'core/logging/app_log.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerBundledLicences();

  final logStore = FileAppLogStore(file: defaultAppLogFile);
  final logger = AppLogger(store: logStore, now: DateTime.now);
  installCrashLogHooks(logger);

  // Read once at start: a CA installed later is trusted after a restart.
  final userCertificates = await const DeviceTrustStoreChannel()
      .userCertificates();
  final httpAdapters = trustingHttpAdapters(
    userCertificates,
    onSkipped: (error) => logger.warning(
      'instance',
      'skipped a user CA certificate (${error.runtimeType})',
    ),
  );

  runApp(
    ProviderScope(
      overrides: [
        appLogStoreProvider.overrideWithValue(logStore),
        appLoggerProvider.overrideWithValue(logger),
        if (httpAdapters != null)
          instanceHttpAdapterFactoryProvider.overrideWithValue(httpAdapters),
      ],
      child: const PaperlessAiApp(),
    ),
  );
}
