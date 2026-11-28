import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/bundled_licences.dart';
import 'core/logging/app_log.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  registerBundledLicences();

  final logStore = FileAppLogStore(file: defaultAppLogFile);

  final previousFlutterError = FlutterError.onError;
  FlutterError.onError = (details) {
    logStore.append(
      AppLogEntry(
        timestamp: DateTime.now(),
        level: AppLogLevel.error,
        tag: 'flutter',
        message: details.exceptionAsString(),
        detail: details.stack?.toString(),
      ),
    );
    previousFlutterError?.call(details);
  };

  final previousPlatformError = PlatformDispatcher.instance.onError;
  PlatformDispatcher.instance.onError = (error, stack) {
    logStore.append(
      AppLogEntry(
        timestamp: DateTime.now(),
        level: AppLogLevel.error,
        tag: 'dart',
        message: error.toString(),
        detail: stack.toString(),
      ),
    );
    return previousPlatformError?.call(error, stack) ?? false;
  };

  runApp(
    ProviderScope(
      overrides: [appLogStoreProvider.overrideWithValue(logStore)],
      child: const PaperlessAiApp(),
    ),
  );
}
