import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/logging/app_log.dart';

void main() {
  group('FileAppLogStore', () {
    late Directory tempDir;
    late File logFile;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('paperless_ai_log_test_');
      logFile = File('${tempDir.path}${Platform.pathSeparator}app_logs.jsonl');
    });

    tearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    test(
      'persists entries across store instances and rotates at maxEntries',
      () async {
        final store = FileAppLogStore(file: () async => logFile, maxEntries: 3);
        for (var i = 0; i < 5; i++) {
          await store.append(
            AppLogEntry(
              timestamp: DateTime.utc(2026, 11, 28, 12, 0, i),
              level: i.isEven ? AppLogLevel.info : AppLogLevel.error,
              tag: 'test',
              message: 'entry $i',
            ),
          );
        }

        final reloaded = FileAppLogStore(
          file: () async => logFile,
          maxEntries: 3,
        );
        final entries = await reloaded.readAll();
        expect(entries.map((e) => e.message).toList(), [
          'entry 2',
          'entry 3',
          'entry 4',
        ]);

        await reloaded.clear();
        expect(await reloaded.readAll(), isEmpty);
      },
    );
  });

  test('formatAppLogsExport includes diagnostic header and entries', () {
    final text = formatAppLogsExport(
      entries: [
        AppLogEntry(
          timestamp: DateTime.utc(2026, 11, 28, 12, 0, 0),
          level: AppLogLevel.error,
          tag: 'instance',
          message: 'GET /api/documents failed (TimeoutError)',
        ),
      ],
      appVersion: '1.2.3 (45)',
      platform: 'android',
      instanceVersion: '4.8.0',
    );
    expect(text, contains('App version: 1.2.3 (45)'));
    expect(text, contains('Platform: android'));
    expect(text, contains('Instance version: 4.8.0'));
    expect(text, contains('[ERROR] [instance] GET /api/documents failed'));
  });
}
