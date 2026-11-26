import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/cache/app_cache.dart';

void main() {
  late Directory root;
  late DateTime clock;

  DiskAppCache cacheWith({int limitBytes = DiskAppCache.defaultLimitBytes}) =>
      DiskAppCache(
        directory: () async => root,
        limitBytes: () async => limitBytes,
        now: () => clock = clock.add(const Duration(seconds: 1)),
      );

  Uint8List bytes(int length, [int fill = 1]) =>
      Uint8List.fromList(List.filled(length, fill));

  setUp(() {
    root = Directory.systemTemp.createTempSync('app_cache_test');
    clock = DateTime(2026, 11, 25);
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  test('the default limit is 500 MB', () {
    expect(DiskAppCache.defaultLimitBytes, 500 * 1024 * 1024);
  });

  test('reads back what was written', () async {
    final cache = cacheWith();

    await cache.write('thumb/42', bytes(3, 7));

    expect(await cache.read('thumb/42'), bytes(3, 7));
    expect(await cache.read('thumb/43'), isNull);
  });

  test('a fresh cache on the same directory keeps the entries', () async {
    await cacheWith().write('thumb/42', bytes(3, 7));

    expect(await cacheWith().read('thumb/42'), bytes(3, 7));
  });

  test('evicts the least recently used entries above the limit', () async {
    final cache = cacheWith(limitBytes: 10);
    await cache.write('thumb/1', bytes(4));
    await cache.write('thumb/2', bytes(4));
    await cache.read('thumb/1');

    await cache.write('thumb/3', bytes(4));

    expect(await cache.read('thumb/1'), isNotNull);
    expect(await cache.read('thumb/2'), isNull);
    expect(await cache.read('thumb/3'), isNotNull);
  });

  test('trim deletes the least recently used entries down to a lowered '
      'limit at once', () async {
    final cache = cacheWith(limitBytes: 12);
    await cache.write('thumb/1', bytes(4));
    await cache.write('thumb/2', bytes(4));
    await cache.write('thumb/3', bytes(4));
    await cache.read('thumb/1');

    await cache.trim(8);

    expect(await cache.size(), 8);
    expect(await cache.read('thumb/1'), isNotNull);
    expect(await cache.read('thumb/2'), isNull);
    expect(await cache.read('thumb/3'), isNotNull);
  });

  test('trim on an empty cache does nothing', () async {
    await cacheWith().trim(8);

    expect(await cacheWith().size(), 0);
  });

  test('an entry larger than the limit is not kept', () async {
    final cache = cacheWith(limitBytes: 10);

    await cache.write('file/1', bytes(11));

    expect(await cache.read('file/1'), isNull);
  });

  test(
    'files other code keeps in sub-folders count toward the limit',
    () async {
      final shared = File('${root.path}/shared/Invoice.pdf')
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes(8))
        ..setLastModifiedSync(clock.subtract(const Duration(days: 1)));
      final cache = cacheWith(limitBytes: 10);

      await cache.write('thumb/1', bytes(4));

      expect(shared.existsSync(), isFalse);
      expect(await cache.read('thumb/1'), isNotNull);
    },
  );

  test('reads the limit afresh, so a lowered limit applies on the next '
      'write', () async {
    var limit = 100;
    final cache = DiskAppCache(
      directory: () async => root,
      limitBytes: () async => limit,
      now: () => clock = clock.add(const Duration(seconds: 1)),
    );
    await cache.write('thumb/1', bytes(8));
    limit = 10;

    await cache.write('thumb/2', bytes(4));

    expect(await cache.read('thumb/1'), isNull);
    expect(await cache.read('thumb/2'), isNotNull);
  });

  test('clear removes every entry', () async {
    final cache = cacheWith();
    await cache.write('thumb/1', bytes(4));
    await cache.write('file/1', bytes(4));

    await cache.clear();

    expect(await cache.read('thumb/1'), isNull);
    expect(await cache.read('file/1'), isNull);
  });

  test('size counts every entry, also files in sub-folders', () async {
    File('${root.path}/shared/Invoice.pdf')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes(8));
    final cache = cacheWith();
    await cache.write('thumb/1', bytes(4));
    await cache.write('file/1', bytes(3));

    expect(await cache.size(), 15);
  });

  test('size is zero before anything was cached', () async {
    root.deleteSync(recursive: true);

    expect(await cacheWith().size(), 0);
  });
}
