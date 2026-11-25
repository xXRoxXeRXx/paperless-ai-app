import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Data the app keeps about the connected Instance (lists, thumbnails, ...).
///
/// Disconnect calls [clear]. Nothing is cached yet: a feature that adds a
/// cache wipes it from [clear].
class AppCache {
  const AppCache();

  Future<void> clear() async {}
}

/// The app's cache. Override in tests to observe [AppCache.clear].
final appCacheProvider = Provider<AppCache>((ref) => const AppCache());
