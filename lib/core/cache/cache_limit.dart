import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../preferences/preference_store.dart';
import 'app_cache.dart';

/// The limits the user can pick for the cache.
const cacheLimitOptions = [
  100 * 1024 * 1024,
  250 * 1024 * 1024,
  500 * 1024 * 1024,
  1024 * 1024 * 1024,
  2048 * 1024 * 1024,
];

/// The most the [AppCache] keeps on disk, in bytes: the user's choice,
/// or [DiskAppCache.defaultLimitBytes] (500 MB). Settings picks it with
/// [select], which trims the cache to it at once; the cache reads it on
/// every write. Settings clears the cache with [clear]. Both refresh
/// [cacheSizeProvider].
class CacheLimitController extends AsyncNotifier<int> {
  static const _key = 'cache_limit_bytes';

  @override
  Future<int> build() async =>
      await ref.watch(preferenceStoreProvider).getInt(_key) ??
      DiskAppCache.defaultLimitBytes;

  /// Keeps [bytes] as the limit, also for the next app start, and trims
  /// the cache to it.
  Future<void> select(int bytes) async {
    await ref.read(preferenceStoreProvider).setInt(_key, bytes);
    state = AsyncData(bytes);
    await ref.read(appCacheProvider).trim(bytes);
    ref.invalidate(cacheSizeProvider);
  }

  /// Empties the cache now.
  Future<void> clear() async {
    await ref.read(appCacheProvider).clear();
    ref.invalidate(cacheSizeProvider);
  }
}

final cacheLimitProvider = AsyncNotifierProvider<CacheLimitController, int>(
  CacheLimitController.new,
);
