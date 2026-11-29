import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/bundled_licences.dart';
import 'core/logging/app_log.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  registerBundledLicences();

  final logStore = FileAppLogStore(file: defaultAppLogFile);
  final logger = AppLogger(store: logStore, now: DateTime.now);
  installCrashLogHooks(logger);

  runApp(
    ProviderScope(
      overrides: [
        appLogStoreProvider.overrideWithValue(logStore),
        appLoggerProvider.overrideWithValue(logger),
      ],
      child: const PaperlessAiApp(),
    ),
  );
}
