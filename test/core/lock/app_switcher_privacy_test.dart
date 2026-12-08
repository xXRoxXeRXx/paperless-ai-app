import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/lock/app_switcher_privacy.dart';
import 'package:paperless_ai/core/logging/app_log.dart';

import '../../support/fake_app_log_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('paperless_ai/app_lock');

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('catches PlatformException and logs only its type', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async {
          throw PlatformException(
            code: 'unavailable',
            message: 'window not attached',
          );
        });
    final store = FakeAppLogStore();
    final logger = AppLogger(store: store, now: () => DateTime(2026, 12, 8));
    final privacy = DeviceAppSwitcherPrivacy(logger: logger);

    await expectLater(privacy.hidePreview(true), completes);

    final entries = await store.readAll();
    expect(entries, hasLength(1));
    expect(entries.single.level, AppLogLevel.warning);
    expect(entries.single.tag, 'app_lock');
    expect(entries.single.detail, 'PlatformException');
  });

  test('ignores MissingPluginException without logging', () async {
    final store = FakeAppLogStore();
    final logger = AppLogger(store: store, now: () => DateTime(2026, 12, 8));
    final privacy = DeviceAppSwitcherPrivacy(logger: logger);

    await expectLater(privacy.hidePreview(true), completes);

    expect(await store.readAll(), isEmpty);
  });
}
