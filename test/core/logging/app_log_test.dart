import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/logging/app_log.dart';

import '../../support/fake_app_log_store.dart';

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

    test('excludes the log directory from device backups on append', () async {
      final nestedLogFile = File(
        '${tempDir.path}${Platform.pathSeparator}logs${Platform.pathSeparator}app_logs.jsonl',
      );
      final excluded = <String>[];
      final store = FileAppLogStore(
        file: () async => nestedLogFile,
        excludeFromBackup: (directory) async {
          expect(await directory.exists(), isTrue);
          excluded.add(directory.path);
        },
      );

      await store.append(
        AppLogEntry(
          timestamp: DateTime.utc(2026, 11, 28, 12, 0, 0),
          level: AppLogLevel.info,
          tag: 'test',
          message: 'hello',
        ),
      );

      expect(excluded, [nestedLogFile.parent.path]);
    });

    test('still persists log entry when backup exclusion fails', () async {
      final store = FileAppLogStore(
        file: () async => logFile,
        excludeFromBackup: (_) =>
            Future<void>.error(PlatformException(code: 'exclude_failed')),
      );

      await store.append(
        AppLogEntry(
          timestamp: DateTime.utc(2026, 11, 28, 12, 0, 0),
          level: AppLogLevel.error,
          tag: 'test',
          message: 'still persisted',
        ),
      );

      final entries = await store.readAll();
      expect(entries.map((e) => e.message).toList(), ['still persisted']);
    });
  });

  test('defaultAppLogFile places app_logs.jsonl in a dedicated logs subdirectory and removes legacy root file', () async {
    final supportDir = await Directory.systemTemp.createTemp(
      'paperless_ai_support_test_',
    );
    addTearDown(() async {
      if (await supportDir.exists()) await supportDir.delete(recursive: true);
    });

    final legacyFile = File(
      '${supportDir.path}${Platform.pathSeparator}app_logs.jsonl',
    );
    await legacyFile.writeAsString('{"ts":"2026-01-01T00:00:00Z"}\n');

    final file = await defaultAppLogFile(
      supportDirectory: () async => supportDir,
    );

    expect(
      file.path,
      '${supportDir.path}${Platform.pathSeparator}logs${Platform.pathSeparator}app_logs.jsonl',
    );
    expect(await legacyFile.exists(), isFalse);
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

  group('installCrashLogHooks', () {
    late FakeAppLogStore store;
    late AppLogger logger;

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      final originalFlutterError = FlutterError.onError;
      final originalPlatformError = PlatformDispatcher.instance.onError;
      addTearDown(() {
        FlutterError.onError = originalFlutterError;
        PlatformDispatcher.instance.onError = originalPlatformError;
      });
      store = FakeAppLogStore();
      logger = AppLogger(
        store: store,
        now: () => DateTime.utc(2026, 11, 29, 12, 0, 0),
      );
      addTearDown(logger.dispose);
    });

    test('routes FlutterError.onError through AppLogger with truncation and forwards to previous handler', () async {
      final forwarded = <FlutterErrorDetails>[];
      FlutterError.onError = forwarded.add;

      var changeCount = 0;
      final sub = logger.changes.listen((_) => changeCount++);
      addTearDown(sub.cancel);

      installCrashLogHooks(logger);

      final longMessage = 'x' * 400;
      final longStack = StackTrace.fromString('frame\n' * 300);
      final details = FlutterErrorDetails(
        exception: Exception(longMessage),
        stack: longStack,
      );
      FlutterError.onError!(details);
      await Future<void>.delayed(Duration.zero);

      expect(forwarded, [details]);
      expect(changeCount, 1);
      expect(store.entries, hasLength(1));
      final entry = store.entries.single;
      expect(entry.level, AppLogLevel.error);
      expect(entry.tag, 'flutter');
      expect(entry.message.length, 301);
      expect(entry.message, endsWith('…'));
      expect(entry.detail, isNotNull);
      expect(entry.detail!.length, 1201);
      expect(entry.detail, endsWith('…'));
    });

    test('routes PlatformDispatcher.onError through AppLogger with truncation and forwards return value', () async {
      final forwarded = <(Object, StackTrace)>[];
      PlatformDispatcher.instance.onError = (error, stack) {
        forwarded.add((error, stack));
        return true;
      };

      var changeCount = 0;
      final sub = logger.changes.listen((_) => changeCount++);
      addTearDown(sub.cancel);

      installCrashLogHooks(logger);

      final error = StateError('y' * 400);
      final stack = StackTrace.fromString('dart-frame\n' * 200);
      final handled = PlatformDispatcher.instance.onError!(error, stack);
      await Future<void>.delayed(Duration.zero);

      expect(handled, isTrue);
      expect(forwarded, [(error, stack)]);
      expect(changeCount, 1);
      expect(store.entries, hasLength(1));
      final entry = store.entries.single;
      expect(entry.level, AppLogLevel.error);
      expect(entry.tag, 'dart');
      expect(entry.message.length, 301);
      expect(entry.message, endsWith('…'));
      expect(entry.detail, isNotNull);
      expect(entry.detail!.length, 1201);
      expect(entry.detail, endsWith('…'));
    });
  });
}
