import 'dart:typed_data';

import 'package:paperless_ai/core/cache/app_cache.dart';

/// In-memory stand-in for the on-disk cache (device seam). Records how
/// often the app wiped it.
class FakeAppCache implements AppCache {
  /// What is cached, by key (for example `thumb/42`).
  final Map<String, Uint8List> entries = {};

  /// Thrown by [remove] while set, as when the storage cannot be written.
  Object? removeError;

  int clears = 0;
  int reads = 0;
  int writes = 0;

  @override
  Future<Uint8List?> read(String key) async {
    reads++;
    return entries[key];
  }

  @override
  Future<void> write(String key, Uint8List bytes) async {
    writes++;
    entries[key] = bytes;
  }

  @override
  Future<void> remove(String key) async {
    if (removeError case final error?) throw error;
    entries.remove(key);
  }

  @override
  Future<void> clear() async {
    clears++;
    entries.clear();
  }
}
