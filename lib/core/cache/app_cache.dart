import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../connection/connection_controller.dart';
import '../credentials/account.dart';
import '../storage/private_file_directory.dart';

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
/// [clear] never race each other. Writes are atomic, so an interrupted write
/// never leaves a partial file behind.
class DiskAppCache implements AppCache {
  DiskAppCache({required Future<Directory> Function() directory})
    : _files = PrivateFileDirectory(
        directory,
        // Cache directories are already excluded from backups by the OS.
        excludeFromBackup: _noopBackupExclusion,
      );

  static Future<void> _noopBackupExclusion(Directory _) async {}

  final PrivateFileDirectory _files;

  static String _name(String key) =>
      key.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');

  @override
  Future<Uint8List?> read(String key) =>
      _files.run((files) => files.readBytes(_name(key)));

  @override
  Future<void> write(String key, Uint8List bytes) =>
      _files.run((files) => files.writeBytes(_name(key), bytes));

  @override
  Future<void> remove(String key) =>
      _files.run((files) => files.delete(_name(key)));

  @override
  Future<void> clear() => _files.run((files) => files.clear());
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
