import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../clock/now.dart';
import '../storage/backup_exclusion.dart';

/// Severity of one [AppLogEntry].
enum AppLogLevel {
  info,
  warning,
  error;

  static AppLogLevel tryParse(Object? value) => switch (value) {
    'error' => error,
    'warning' => warning,
    _ => info,
  };
}

/// One diagnostic entry kept locally on the device. Never holds API Keys,
/// passwords, auth headers or Document contents.
class AppLogEntry {
  const AppLogEntry({
    required this.timestamp,
    required this.level,
    required this.tag,
    required this.message,
    this.detail,
  });

  final DateTime timestamp;
  final AppLogLevel level;
  final String tag;
  final String message;
  final String? detail;

  Map<String, Object?> toJson() => {
    'ts': timestamp.toUtc().toIso8601String(),
    'level': level.name,
    'tag': tag,
    'message': message,
    if (detail != null && detail!.isNotEmpty) 'detail': detail,
  };

  static AppLogEntry? tryParse(String line) {
    if (line.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(line);
      if (decoded is! Map) return null;
      final ts = DateTime.tryParse(decoded['ts'] as String? ?? '');
      final tag = decoded['tag'];
      final message = decoded['message'];
      if (ts == null || tag is! String || message is! String) return null;
      final detail = decoded['detail'];
      return AppLogEntry(
        timestamp: ts,
        level: AppLogLevel.tryParse(decoded['level']),
        tag: tag,
        message: message,
        detail: detail is String && detail.isNotEmpty ? detail : null,
      );
    } on FormatException {
      return null;
    }
  }

  /// Plain-text representation for copying or sharing logs.
  String format() {
    final ts = timestamp.toUtc().toIso8601String();
    final lvl = level.name.toUpperCase();
    final base = '$ts [$lvl] [$tag] $message';
    if (detail == null || detail!.isEmpty) return base;
    return '$base\n$detail';
  }
}

/// Persistent ring buffer for local diagnostic logs (device seam).
abstract interface class AppLogStore {
  /// All stored entries in chronological order (oldest first).
  Future<List<AppLogEntry>> readAll();

  /// Appends [entry] and rotates older entries once the cap is exceeded.
  Future<void> append(AppLogEntry entry);

  /// Removes every stored log entry.
  Future<void> clear();
}

/// [AppLogStore] backed by a rotating JSONL file on disk, keeping at most
/// [maxEntries] entries so it survives restarts without growing unboundedly.
class FileAppLogStore implements AppLogStore {
  FileAppLogStore({
    required this._file,
    this.maxEntries = defaultMaxEntries,
    Future<void> Function(Directory directory)? excludeFromBackup,
  }) : _excludeFromBackup = excludeFromBackup ?? excludeDirectoryFromBackup;

  static const defaultMaxEntries = 500;

  final Future<File> Function() _file;
  final int maxEntries;
  final Future<void> Function(Directory directory) _excludeFromBackup;

  Future<void> _queue = Future.value();

  Future<T> _serial<T>(Future<T> Function() operation) {
    final result = _queue.then((_) => operation());
    _queue = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<List<AppLogEntry>> _readUnsafe() async {
    final file = await _file();
    if (!await file.exists()) return const [];
    try {
      final lines = await file.readAsLines();
      return [for (final line in lines) ?AppLogEntry.tryParse(line)];
    } on FileSystemException {
      return const [];
    }
  }

  @override
  Future<List<AppLogEntry>> readAll() => _serial(_readUnsafe);

  @override
  Future<void> append(AppLogEntry entry) => _serial(() async {
    try {
      final file = await _file();
      final entries = await _readUnsafe();
      final next = [...entries, entry];
      final trimmed = next.length > maxEntries
          ? next.sublist(next.length - maxEntries)
          : next;
      await file.parent.create(recursive: true);
      try {
        await _excludeFromBackup(file.parent);
      } on PlatformException {
        // Best-effort backup exclusion; logging must never crash the app.
      } on MissingPluginException {
        // Best-effort backup exclusion; logging must never crash the app.
      }
      final encoded = trimmed.map((e) => jsonEncode(e.toJson())).join('\n');
      await file.writeAsString(
        encoded.isEmpty ? '' : '$encoded\n',
        flush: true,
      );
    } on FileSystemException {
      // Logging must never crash the app.
    }
  });

  @override
  Future<void> clear() => _serial(() async {
    try {
      final file = await _file();
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // Best-effort clear.
    }
  });
}

/// Default location of the rotating log file, inside a dedicated `logs`
/// subdirectory so it can be excluded from iOS device backups independently.
/// Also removes any legacy `app_logs.jsonl` left in the root support directory
/// by earlier versions so it is not included in device backups.
Future<File> defaultAppLogFile({
  Future<Directory> Function()? supportDirectory,
}) async {
  final dir = await (supportDirectory ?? getApplicationSupportDirectory)();
  final sep = Platform.pathSeparator;
  final legacy = File('${dir.path}${sep}app_logs.jsonl');
  try {
    if (await legacy.exists()) await legacy.delete();
  } on FileSystemException {
    // Best-effort cleanup; logging must never crash the app.
  }
  return File('${dir.path}${sep}logs${sep}app_logs.jsonl');
}

/// App-wide logger writing sanitized diagnostic entries to [AppLogStore].
class AppLogger {
  AppLogger({required this._store, required this._now});

  static const _maxMessageLength = 300;
  static const _maxDetailLength = 1200;

  final AppLogStore _store;
  final DateTime Function() _now;
  final _changes = StreamController<void>.broadcast();

  /// Fires after an entry is appended or the log is cleared.
  Stream<void> get changes => _changes.stream;

  Future<List<AppLogEntry>> readAll() => _store.readAll();

  Future<void> log(
    AppLogLevel level,
    String tag,
    String message, {
    String? detail,
  }) async {
    final entry = AppLogEntry(
      timestamp: _now(),
      level: level,
      tag: tag,
      message: _truncate(message, _maxMessageLength),
      detail: detail == null ? null : _truncate(detail, _maxDetailLength),
    );
    await _store.append(entry);
    if (!_changes.isClosed) _changes.add(null);
  }

  Future<void> info(String tag, String message, {String? detail}) =>
      log(AppLogLevel.info, tag, message, detail: detail);

  Future<void> warning(String tag, String message, {String? detail}) =>
      log(AppLogLevel.warning, tag, message, detail: detail);

  Future<void> error(String tag, String message, {String? detail}) =>
      log(AppLogLevel.error, tag, message, detail: detail);

  Future<void> clear() async {
    await _store.clear();
    if (!_changes.isClosed) _changes.add(null);
  }

  void dispose() {
    _changes.close();
  }

  static String _truncate(String value, int max) {
    final trimmed = value.trim();
    if (trimmed.length <= max) return trimmed;
    return '${trimmed.substring(0, max)}…';
  }
}

/// Routes uncaught Flutter and platform errors through [logger] so crash
/// entries go through the same truncation and notification pipeline as normal
/// logs, while forwarding to any previously installed handlers.
void installCrashLogHooks(AppLogger logger) {
  final previousFlutterError = FlutterError.onError;
  FlutterError.onError = (details) {
    unawaited(
      logger.error(
        'flutter',
        details.exceptionAsString(),
        detail: details.stack?.toString(),
      ),
    );
    previousFlutterError?.call(details);
  };

  final previousPlatformError = PlatformDispatcher.instance.onError;
  PlatformDispatcher.instance.onError = (error, stack) {
    unawaited(logger.error('dart', error.toString(), detail: stack.toString()));
    return previousPlatformError?.call(error, stack) ?? false;
  };
}

/// Formats [entries] together with a short diagnostic header for copying
/// or sharing in a bug report.
String formatAppLogsExport({
  required List<AppLogEntry> entries,
  String? appVersion,
  String? platform,
  String? instanceVersion,
}) {
  final buffer = StringBuffer()
    ..writeln('Paperless-AI App Logs')
    ..writeln('App version: ${appVersion ?? 'unknown'}')
    ..writeln('Platform: ${platform ?? Platform.operatingSystem}')
    ..writeln('Instance version: ${instanceVersion ?? 'not connected'}')
    ..writeln('---');
  for (final entry in entries) {
    buffer.writeln(entry.format());
  }
  return buffer.toString().trimRight();
}

/// Device seam for local diagnostic logs. Override in tests with an
/// in-memory fake.
final appLogStoreProvider = Provider<AppLogStore>(
  (ref) => FileAppLogStore(file: defaultAppLogFile),
);

/// App-wide logger backed by [appLogStoreProvider].
final appLoggerProvider = Provider<AppLogger>((ref) {
  final logger = AppLogger(
    store: ref.watch(appLogStoreProvider),
    now: ref.watch(nowProvider),
  );
  ref.onDispose(logger.dispose);
  return logger;
});

/// Live list of stored log entries (oldest first; the UI shows newest first).
class AppLogsController extends AsyncNotifier<List<AppLogEntry>> {
  @override
  Future<List<AppLogEntry>> build() async {
    final logger = ref.watch(appLoggerProvider);
    final sub = logger.changes.listen((_) => ref.invalidateSelf());
    ref.onDispose(sub.cancel);
    return logger.readAll();
  }

  Future<void> clear() => ref.read(appLoggerProvider).clear();
}

final appLogsProvider =
    AsyncNotifierProvider<AppLogsController, List<AppLogEntry>>(
      AppLogsController.new,
    );
