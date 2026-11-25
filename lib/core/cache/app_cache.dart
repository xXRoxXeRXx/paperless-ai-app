import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Data the app keeps about the connected Instance (lists, thumbnails, ...).
///
/// Disconnect calls [clear]. Nothing is cached yet; features that add a
/// cache register it in [CompositeAppCache] via [appCacheProvider].
abstract interface class AppCache {
  Future<void> clear();
}

/// Clears several caches at once.
class CompositeAppCache implements AppCache {
  const CompositeAppCache([this.caches = const []]);

  final List<AppCache> caches;

  @override
  Future<void> clear() async {
    for (final cache in caches) {
      await cache.clear();
    }
  }
}

/// Every cache the app owns. Override in tests to observe [AppCache.clear].
final appCacheProvider = Provider<AppCache>((ref) => const CompositeAppCache());
