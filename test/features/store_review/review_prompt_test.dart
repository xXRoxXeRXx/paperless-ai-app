import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/store_review/data/review_prompt.dart';

import '../../support/fake_app_lock.dart';
import '../../support/fake_preference_store.dart';
import '../../support/fake_store_review.dart';

void main() {
  late FakePreferenceStore preferences;
  late FakeStoreReview store;
  late FakeClock clock;
  late String version;
  late bool foreground;

  /// A freshly started app on the same device.
  ReviewPrompt start() => ReviewPrompt(
    preferences: preferences,
    store: store,
    now: clock.call,
    appVersion: () async => version,
    isForeground: () => foreground,
  );

  Future<void> use(ReviewPrompt prompt, {int days = 0, int uploads = 0}) async {
    for (var i = 0; i < days; i++) {
      clock.advance(const Duration(days: 1));
      await prompt.noteForeground();
    }
    for (var i = 0; i < uploads; i++) {
      await prompt.noteManualUpload();
    }
  }

  setUp(() {
    preferences = FakePreferenceStore();
    store = FakeStoreReview(storeInstall: true);
    clock = FakeClock();
    version = '1.0.0 (1)';
    foreground = true;
  });

  test('asks with the fifth manual upload, not before', () async {
    final prompt = start();
    await use(prompt, days: 7, uploads: 4);
    expect(store.requests, 0);
    await use(prompt, uploads: 1);
    expect(store.requests, 1);
  });

  test('asks only from the seventh active day on', () async {
    final prompt = start();
    await use(prompt, days: 6, uploads: 10);
    expect(store.requests, 0);
    await use(prompt, days: 1);
    expect(store.requests, 0, reason: 'only an upload is a good moment');
    await use(prompt, uploads: 1);
    expect(store.requests, 1);
  });

  test('counts a day once, however often the app is opened', () async {
    final prompt = start();
    for (var i = 0; i < 10; i++) {
      await prompt.noteForeground();
    }
    await start().noteForeground();
    expect(preferences.values[ReviewPrompt.activeDaysKey], 1);
  });

  test('never asks when not installed from a store', () async {
    store.storeInstall = false;
    await use(start(), days: 30, uploads: 30);
    expect(store.requests, 0);
  });

  test('asks once per version, also long after', () async {
    await use(start(), days: 7, uploads: 5);
    expect(store.requests, 1);
    clock.advance(const Duration(days: 200));
    await use(start(), uploads: 1);
    expect(store.requests, 1);
    version = '1.0.0 (2)';
    await use(start(), uploads: 1);
    expect(store.requests, 2);
  });

  test('waits 90 days before it asks again in a new version', () async {
    await use(start(), days: 7, uploads: 5);
    version = '1.1.0 (2)';
    clock.advance(const Duration(days: 90) - const Duration(seconds: 1));
    await use(start(), uploads: 1);
    expect(store.requests, 1);
    clock.advance(const Duration(seconds: 1));
    await use(start(), uploads: 1);
    expect(store.requests, 2);
  });

  test('does not ask after a problem until the next app start', () async {
    final prompt = start();
    await use(prompt, days: 7, uploads: 4);
    prompt.noteProblem();
    await use(prompt, uploads: 3);
    expect(store.requests, 0);
    await use(start(), uploads: 1);
    expect(store.requests, 1);
  });

  test('does not ask, or use up the version, in the background', () async {
    final prompt = start();
    await use(prompt, days: 7, uploads: 4);
    foreground = false;
    await use(prompt, uploads: 1);
    expect(store.requests, 0);
    foreground = true;
    await use(prompt, uploads: 1);
    expect(store.requests, 1);
  });

  test('keeps the request before it asks the OS', () async {
    Map<String, Object>? kept;
    store.onRequest = () => kept = {...preferences.values};
    await use(start(), days: 7, uploads: 5);
    expect(
      kept,
      allOf(
        containsPair(
          ReviewPrompt.requestedAtKey,
          clock.now.millisecondsSinceEpoch,
        ),
        containsPair(ReviewPrompt.requestedVersionKey, version),
      ),
    );
  });
}
