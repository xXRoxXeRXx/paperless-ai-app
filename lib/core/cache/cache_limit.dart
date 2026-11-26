import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../preferences/preference_store.dart';
import 'app_cache.dart';

/// The most the [AppCache] keeps on disk, in bytes: the user's choice,
/// or [DiskAppCache.defaultLimitBytes] (500 MB). Settings picks it with
/// [select]; the cache reads it on every write.
class CacheLimitController extends AsyncNotifier<int> {
  static const _key = 'cache_limit_bytes';

  @override
  Future<int> build() async =>
      await ref.watch(preferenceStoreProvider).getInt(_key) ??
      DiskAppCache.defaultLimitBytes;

  /// Keeps [bytes] as the limit, also for the next app start.
  Future<void> select(int bytes) async {
    await ref.read(preferenceStoreProvider).setInt(_key, bytes);
    state = AsyncData(bytes);
  }
}

final cacheLimitProvider = AsyncNotifierProvider<CacheLimitController, int>(
  CacheLimitController.new,
);
