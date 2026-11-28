import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'cache_limit.dart';

/// Data the app keeps on the device about the connected Instance:
/// thumbnails and recently opened Document files (device seam).
///
/// Keys are namespaced by kind, for example `thumb/42` or `file/42`.
/// Disconnect calls [clear], so nothing outlives the connection.
abstract interface class AppCache {
  /// The bytes stored under [key], or null when there are none.
  Future<Uint8List?> read(String key);

  /// Stores [bytes] under [key], replacing what was there.
  Future<void> write(String key, Uint8List bytes);

  /// Deletes the entry stored under [key]; nothing happens when there is none.
  Future<void> remove(String key);

  /// Deletes the least recently used entries until at most [limitBytes]
  /// remain, for a limit the user just lowered.
  Future<void> trim(int limitBytes);

  /// Deletes every entry.
  Future<void> clear();

  /// How many bytes the cache holds on the device.
  Future<int> size();
}

/// [AppCache] in files on disk, limited to what [limitBytes] answers in
/// total. Above the limit the least recently used entries are deleted
/// first. The limit is read on every write; [trim] applies a lowered one
/// at once.
class DiskAppCache implements AppCache {
  DiskAppCache({
    required this._directory,
    Future<int> Function()? limitBytes,
    DateTime Function()? now,
  }) : _limitBytes = limitBytes ?? (() async => defaultLimitBytes),
       _now = now ?? DateTime.now;

  /// 500 MB.
  static const defaultLimitBytes = 500 * 1024 * 1024;

  /// The most the cache keeps on disk, in bytes.
  final Future<int> Function() _limitBytes;

  final Future<Directory> Function() _directory;
  final DateTime Function() _now;

  /// Runs every operation after the previous one, so an eviction or a
  /// [clear] never races a write.
  Future<void> _queue = Future.value();

  Future<T> _serial<T>(Future<T> Function() operation) {
    final result = _queue.then((_) => operation());
    _queue = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<File> _fileFor(String key) async {
    final directory = await _directory();
    final name = key.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return File('${directory.path}${Platform.pathSeparator}$name');
  }

  @override
  Future<Uint8List?> read(String key) => _serial(() async {
    final file = await _fileFor(key);
    try {
      final bytes = await file.readAsBytes();
      // The modification time records the last use, for eviction.
      await file.setLastModified(_now());
      return bytes;
    } on FileSystemException {
      return null;
    }
  });

  @override
  Future<void> write(String key, Uint8List bytes) => _serial(() async {
    final file = await _fileFor(key);
    final limitBytes = await _limitBytes();
    if (bytes.length > limitBytes) {
      if (await file.exists()) await file.delete();
      return;
    }
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
    await file.setLastModified(_now());
    await _evict(limitBytes);
  });

  Future<void> _evict(int limitBytes) async {
    final directory = await _directory();
    final entries = <(File, FileStat)>[];
    // Files other device code keeps in sub-folders (such as handed-over
    // files) count too, and go by the same least-recently-used order.
    await for (final entity in directory.list(recursive: true)) {
      if (entity is File) entries.add((entity, await entity.stat()));
    }
    entries.sort((a, b) => a.$2.modified.compareTo(b.$2.modified));
    var total = entries.fold<int>(0, (sum, e) => sum + e.$2.size);
    for (final (file, stat) in entries) {
      if (total <= limitBytes) break;
      await file.delete();
      total -= stat.size;
    }
  }

  @override
  Future<void> remove(String key) => _serial(() async {
    final file = await _fileFor(key);
    if (await file.exists()) await file.delete();
  });

  @override
  Future<void> trim(int limitBytes) => _serial(() async {
    if (await (await _directory()).exists()) await _evict(limitBytes);
  });

  @override
  Future<int> size() => _serial(() async {
    final directory = await _directory();
    if (!await directory.exists()) return 0;
    var total = 0;
    await for (final entity in directory.list(recursive: true)) {
      if (entity is File) total += (await entity.stat()).size;
    }
    return total;
  });

  @override
  Future<void> clear() => _serial(() async {
    final directory = await _directory();
    if (await directory.exists()) await directory.delete(recursive: true);
  });
}

/// The app's cache, in the platform cache directory, limited to the
/// user's [cacheLimitProvider] setting. Override in tests
/// with an in-memory fake.
final appCacheProvider = Provider<AppCache>(
  (ref) => DiskAppCache(
    directory: instanceCacheDirectory,
    // An unreadable setting must not stop caching: fall back to 500 MB.
    limitBytes: () => ref
        .read(cacheLimitProvider.future)
        .catchError((Object _) => DiskAppCache.defaultLimitBytes),
  ),
);

/// How much the cache holds on the device, read afresh each time it is
/// watched.
final cacheSizeProvider = FutureProvider.autoDispose<int>(
  (ref) => ref.watch(appCacheProvider).size(),
);

/// Where [DiskAppCache] keeps its files. Other device code may keep files
/// about the Instance in sub-folders here; they count toward the limit
/// and [AppCache.clear] deletes them too.
Future<Directory> instanceCacheDirectory() async {
  final base = await getApplicationCacheDirectory();
  return Directory('${base.path}${Platform.pathSeparator}instance_cache');
}
