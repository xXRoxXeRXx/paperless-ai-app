import 'dart:typed_data';

import 'package:paperless_ai/core/cache/app_cache.dart';

/// In-memory stand-in for the on-disk cache (device seam). Records how
/// often the app wiped it.
class FakeAppCache implements AppCache {
  /// What is cached, by key (for example `thumb/42`).
  final Map<String, Uint8List> entries = {};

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
    entries.remove(key);
  }

  /// Deletes the oldest entries first, standing for the least recently
  /// used ones.
  @override
  Future<void> trim(int limitBytes) async {
    while (await size() > limitBytes) {
      entries.remove(entries.keys.first);
    }
  }

  @override
  Future<int> size() async =>
      entries.values.fold<int>(0, (sum, bytes) => sum + bytes.length);

  @override
  Future<void> clear() async {
    clears++;
    entries.clear();
  }
}
