import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/cache/cache_limit.dart';

class _MemoryCacheLimitStore implements CacheLimitStore {
  int? stored;

  @override
  Future<int?> read() async => stored;

  @override
  Future<void> write(int bytes) async => stored = bytes;
}

void main() {
  late _MemoryCacheLimitStore store;

  ProviderContainer container() {
    final container = ProviderContainer(
      overrides: [cacheLimitStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);
    return container;
  }

  setUp(() => store = _MemoryCacheLimitStore());

  test('is 500 MB until the user picks another limit', () async {
    expect(
      await container().read(cacheLimitProvider.future),
      500 * 1024 * 1024,
    );
  });

  test('a picked limit is kept for the next app start', () async {
    await container()
        .read(cacheLimitProvider.notifier)
        .select(100 * 1024 * 1024);

    expect(
      await container().read(cacheLimitProvider.future),
      100 * 1024 * 1024,
    );
  });
}
