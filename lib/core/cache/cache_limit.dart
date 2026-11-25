import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_cache.dart';

/// Where the user's cache size limit is kept (device seam).
abstract interface class CacheLimitStore {
  /// The stored limit in bytes; null when the user never picked one.
  Future<int?> read();

  Future<void> write(int bytes);
}

/// Keeps the limit in shared preferences.
class SharedPreferencesCacheLimitStore implements CacheLimitStore {
  SharedPreferencesCacheLimitStore([SharedPreferencesAsync? prefs])
    : _prefs = prefs ?? SharedPreferencesAsync();

  static const _key = 'cache_limit_bytes';

  final SharedPreferencesAsync _prefs;

  @override
  Future<int?> read() => _prefs.getInt(_key);

  @override
  Future<void> write(int bytes) => _prefs.setInt(_key, bytes);
}

/// The cache limit store. Tests override it with a fake.
final cacheLimitStoreProvider = Provider<CacheLimitStore>(
  (ref) => SharedPreferencesCacheLimitStore(),
);

/// The most the [AppCache] keeps on disk, in bytes: the user's choice,
/// or [DiskAppCache.defaultLimitBytes] (500 MB). A settings screen picks
/// it with [select]; the cache reads it on every write.
class CacheLimitController extends AsyncNotifier<int> {
  @override
  Future<int> build() async =>
      await ref.watch(cacheLimitStoreProvider).read() ??
      DiskAppCache.defaultLimitBytes;

  /// Keeps [bytes] as the limit, also for the next app start.
  Future<void> select(int bytes) async {
    await ref.read(cacheLimitStoreProvider).write(bytes);
    state = AsyncData(bytes);
  }
}

final cacheLimitProvider = AsyncNotifierProvider<CacheLimitController, int>(
  CacheLimitController.new,
);
