import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_type.dart';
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

    test('appends without rewriting the file until a trim is due', () async {
      await logFile.writeAsString('not-json-marker\n');
      final store = FileAppLogStore(file: () async => logFile, maxEntries: 4);

      for (var i = 0; i < 3; i++) {
        await store.append(
          AppLogEntry(
            timestamp: DateTime.utc(2026, 11, 28, 12, 0, i),
            level: AppLogLevel.info,
            tag: 'test',
            message: 'entry $i',
          ),
        );
      }

      // Existing bytes stay untouched on normal appends (no rewrite).
      final beforeTrim = await logFile.readAsLines();
      expect(beforeTrim.first, 'not-json-marker');
      expect(beforeTrim, hasLength(4));

      // The 4th append triggers periodic compaction, removing the marker.
      await store.append(
        AppLogEntry(
          timestamp: DateTime.utc(2026, 11, 28, 12, 0, 3),
          level: AppLogLevel.info,
          tag: 'test',
          message: 'entry 3',
        ),
      );

      final afterTrim = await logFile.readAsLines();
      expect(afterTrim.first, isNot('not-json-marker'));
      expect(afterTrim, hasLength(4));
      expect((await store.readAll()).map((e) => e.message).toList(), [
        'entry 0',
        'entry 1',
        'entry 2',
        'entry 3',
      ]);
    });

    test('enforces the 500-entry default limit across appends and compacts on disk', () async {
      final store = FileAppLogStore(file: () async => logFile);

      for (var i = 0; i < 550; i++) {
        await store.append(
          AppLogEntry(
            timestamp: DateTime.utc(2026, 11, 28).add(Duration(seconds: i)),
            level: AppLogLevel.info,
            tag: 'test',
            message: 'entry $i',
          ),
        );
      }

      final entries = await store.readAll();
      expect(entries, hasLength(FileAppLogStore.defaultMaxEntries));
      expect(entries.first.message, 'entry 50');
      expect(entries.last.message, 'entry 549');

      // Append up to 1000 total to trigger the second compaction.
      for (var i = 550; i < 1000; i++) {
        await store.append(
          AppLogEntry(
            timestamp: DateTime.utc(2026, 11, 28).add(Duration(seconds: i)),
            level: AppLogLevel.info,
            tag: 'test',
            message: 'entry $i',
          ),
        );
      }

      final rawLines = await logFile.readAsLines();
      expect(rawLines, hasLength(FileAppLogStore.defaultMaxEntries));
      final latest = await store.readAll();
      expect(latest.first.message, 'entry 500');
      expect(latest.last.message, 'entry 999');
    });

    test('trims an oversized pre-existing file on the first append', () async {
      final storeA = FileAppLogStore(file: () async => logFile, maxEntries: 2);
      // Write a file larger than maxEntries * 512 bytes directly.
      final bigEntry = AppLogEntry(
        timestamp: DateTime.utc(2026, 11, 28, 12, 0, 0),
        level: AppLogLevel.info,
        tag: 'test',
        message: 'x' * 300,
        detail: 'd' * 900,
      );
      await storeA.append(bigEntry);
      await storeA.append(bigEntry);

      // New store instance sees an oversized file and trims on its first append.
      final storeB = FileAppLogStore(file: () async => logFile, maxEntries: 2);
      await storeB.append(
        AppLogEntry(
          timestamp: DateTime.utc(2026, 11, 28, 12, 0, 1),
          level: AppLogLevel.info,
          tag: 'test',
          message: 'newest',
        ),
      );

      final rawLines = await logFile.readAsLines();
      expect(rawLines, hasLength(2));
      expect((await storeB.readAll()).last.message, 'newest');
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
      instanceType: InstanceType.paperlessNgx,
    );
    expect(text, contains('App version: 1.2.3 (45)'));
    expect(text, contains('Instance type: Paperless-ngx'));
    expect(text, contains('Platform: android'));
    expect(text, contains('Instance version: 4.8.0'));
    expect(text, contains('[ERROR] [instance] GET /api/documents failed'));
  });

  test('AppLogger redacts the message and detail before storing', () async {
    final store = FakeAppLogStore();
    final logger = AppLogger(
      store: store,
      now: () => DateTime.utc(2026, 12, 7),
    );
    addTearDown(logger.dispose);

    await logger.warning(
      'test',
      'x-api-key: key-in-message',
      detail: 'Authorization: Bearer token-in-detail',
    );

    final entry = store.entries.single;
    expect(entry.message, 'x-api-key: <redacted>');
    expect(entry.detail, 'Authorization: <redacted>');
  });

  test('AppLogger redacts before truncating', () async {
    final store = FakeAppLogStore();
    final logger = AppLogger(
      store: store,
      now: () => DateTime.utc(2026, 12, 7),
    );
    addTearDown(logger.dispose);

    // The secret straddles the 300 character cut.
    await logger.info('test', '${'x' * 280} password=${'s' * 40}');

    expect(store.entries.single.message, isNot(contains('s' * 10)));
  });

  group('installCrashLogHooks', () {
    late FakeAppLogStore store;
    late AppLogger logger;
    late int changeCount;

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
      changeCount = 0;
      final sub = logger.changes.listen((_) => changeCount++);
      addTearDown(sub.cancel);
    });

    void expectTruncatedCrashEntry({required String tag}) {
      expect(changeCount, 1);
      expect(store.entries, hasLength(1));
      final entry = store.entries.single;
      expect(entry.level, AppLogLevel.error);
      expect(entry.tag, tag);
      expect(entry.message.length, 301);
      expect(entry.message, endsWith('…'));
      expect(entry.detail, isNotNull);
      expect(entry.detail!.length, 1201);
      expect(entry.detail, endsWith('…'));
    }

    test('routes FlutterError.onError through AppLogger with truncation and forwards to previous handler', () async {
      final forwarded = <FlutterErrorDetails>[];
      FlutterError.onError = forwarded.add;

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
      expectTruncatedCrashEntry(tag: 'flutter');
    });

    test('routes PlatformDispatcher.onError through AppLogger with truncation and forwards return value', () async {
      final forwarded = <(Object, StackTrace)>[];
      PlatformDispatcher.instance.onError = (error, stack) {
        forwarded.add((error, stack));
        return true;
      };

      installCrashLogHooks(logger);

      final error = StateError('y' * 400);
      final stack = StackTrace.fromString('dart-frame\n' * 200);
      final handled = PlatformDispatcher.instance.onError!(error, stack);
      await Future<void>.delayed(Duration.zero);

      expect(handled, isTrue);
      expect(forwarded, [(error, stack)]);
      expectTruncatedCrashEntry(tag: 'dart');
    });

    test(
      'keeps the source of an uncaught FormatException out of the log',
      () async {
        PlatformDispatcher.instance.onError = (_, _) => true;
        installCrashLogHooks(logger);

        const error = FormatException(
          'Unexpected character',
          '{"title": "Secret Invoice"}',
          2,
        );
        PlatformDispatcher.instance.onError!(error, StackTrace.empty);
        await Future<void>.delayed(Duration.zero);

        final entry = store.entries.single;
        expect(
          entry.message,
          startsWith('FormatException: Unexpected character'),
        );
        expect(entry.message, isNot(contains('Secret Invoice')));
      },
    );

    test('keeps the source of a FormatException reported to FlutterError out of the log', () async {
      FlutterError.onError = (_) {};
      installCrashLogHooks(logger);

      FlutterError.onError!(
        const FlutterErrorDetails(
          exception: FormatException('Invalid date format', 'Secret Invoice'),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(store.entries.single.message, isNot(contains('Secret Invoice')));
    });
  });
}
