import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/cache/app_cache.dart';

void main() {
  late Directory root;

  DiskAppCache makeCache() => DiskAppCache(directory: () async => root);

  Uint8List bytes(int length, [int fill = 1]) =>
      Uint8List.fromList(List.filled(length, fill));

  setUp(() {
    root = Directory.systemTemp.createTempSync('app_cache_test');
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  test('reads back what was written', () async {
    final cache = makeCache();

    await cache.write('thumb/42', bytes(3, 7));

    expect(await cache.read('thumb/42'), bytes(3, 7));
    expect(await cache.read('thumb/43'), isNull);
  });

  test('writing the same key replaces the previous value', () async {
    final cache = makeCache();
    await cache.write('thumb/42', bytes(3, 7));

    await cache.write('thumb/42', bytes(2, 9));

    expect(await cache.read('thumb/42'), bytes(2, 9));
  });

  test('a fresh cache on the same directory keeps the entries', () async {
    await makeCache().write('thumb/42', bytes(3, 7));

    expect(await makeCache().read('thumb/42'), bytes(3, 7));
  });

  test('remove deletes a single entry and ignores missing keys', () async {
    final cache = makeCache();
    await cache.write('thumb/1', bytes(4));
    await cache.write('thumb/2', bytes(4));

    await cache.remove('thumb/1');
    await cache.remove('thumb/missing');

    expect(await cache.read('thumb/1'), isNull);
    expect(await cache.read('thumb/2'), bytes(4));
  });

  test('clear removes every entry', () async {
    final cache = makeCache();
    await cache.write('thumb/1', bytes(4));
    await cache.write('file/1', bytes(4));

    await cache.clear();

    expect(await cache.read('thumb/1'), isNull);
    expect(await cache.read('file/1'), isNull);
  });

  test('clear succeeds when the cache directory does not exist', () async {
    root.deleteSync(recursive: true);

    await makeCache().clear();

    expect(root.existsSync(), isFalse);
  });
}
