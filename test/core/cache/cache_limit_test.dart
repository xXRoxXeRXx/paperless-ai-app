import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/cache/cache_limit.dart';

import '../../support/fake_preference_store.dart';
import '../../support/test_container.dart';

void main() {
  late FakePreferenceStore preferences;

  setUp(() => preferences = FakePreferenceStore());

  test('is 500 MB until the user picks another limit', () async {
    final container = testContainer(preferences: preferences);

    expect(await container.read(cacheLimitProvider.future), 500 * 1024 * 1024);
  });

  test('a picked limit is kept for the next app start', () async {
    await testContainer(preferences: preferences)
        .read(cacheLimitProvider.notifier)
        .select(100 * 1024 * 1024);

    final restarted = testContainer(preferences: preferences);
    expect(await restarted.read(cacheLimitProvider.future), 100 * 1024 * 1024);
  });
}
