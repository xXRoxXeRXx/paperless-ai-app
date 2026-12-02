import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../connection/connection_controller.dart';
import '../credentials/account.dart';
import '../storage/serial_queue.dart';

/// Data the app keeps on the device about one Account's Instance:
/// thumbnails and recently opened Document files (device seam).
///
/// Keys are namespaced by kind, for example `thumb/42` or `file/42`.
/// Signing out of the Account calls [clear], so nothing outlives it.
abstract interface class AppCache {
  /// The bytes stored under [key], or null when there are none.
  Future<Uint8List?> read(String key);

  /// Stores [bytes] under [key], replacing what was there.
  Future<void> write(String key, Uint8List bytes);

  /// Deletes the entry stored under [key]; nothing happens when there is none.
  Future<void> remove(String key);

  /// Deletes every entry.
  Future<void> clear();
}

/// [AppCache] in files on disk, serialized so reads, writes, removals, and
/// [clear] never race each other.
class DiskAppCache implements AppCache {
  DiskAppCache({required this._directory});

  final Future<Directory> Function() _directory;

  /// Runs every operation after the previous one, so a [clear] or [remove]
  /// never races a write or read.
  final _queue = SerialQueue();

  Future<File> _fileFor(String key) async {
    final directory = await _directory();
    final name = key.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return File('${directory.path}${Platform.pathSeparator}$name');
  }

  @override
  Future<Uint8List?> read(String key) => _queue.run(() async {
    final file = await _fileFor(key);
    try {
      return await file.readAsBytes();
    } on FileSystemException {
      return null;
    }
  });

  @override
  Future<void> write(String key, Uint8List bytes) => _queue.run(() async {
    final file = await _fileFor(key);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
  });

  @override
  Future<void> remove(String key) => _queue.run(() async {
    final file = await _fileFor(key);
    if (await file.exists()) await file.delete();
  });

  @override
  Future<void> clear() => _queue.run(() async {
    final directory = await _directory();
    if (await directory.exists()) await directory.delete(recursive: true);
  });
}

/// The cache of the Account with the given id, in the platform cache
/// directory. Override in tests with an in-memory fake.
final appCacheForAccountProvider = Provider.family<AppCache, String>(
  (ref, accountId) => DiskAppCache(
    directory: () async {
      final base = await getApplicationCacheDirectory();
      final name = accountScoped('instance_cache', accountId);
      return Directory('${base.path}${Platform.pathSeparator}$name');
    },
  ),
);

/// The cache of the active Account.
final appCacheProvider = Provider<AppCache>(
  (ref) =>
      ref.watch(appCacheForAccountProvider(ref.watch(activeAccountIdProvider))),
);
