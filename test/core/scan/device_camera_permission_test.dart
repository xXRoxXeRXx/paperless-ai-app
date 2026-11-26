import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/scan/camera_permission.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('paperless_ai/camera');
  late List<String> calls;

  setUp(() {
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          return null;
        });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    test(
      'opens the app page in the system settings on ${platform.name}',
      () async {
        debugDefaultTargetPlatformOverride = platform;

        await const DeviceCameraPermission().openSettings();

        expect(calls, ['openSettings']);
      },
    );
  }

  test('on Android the camera counts as granted without asking', () async {
    // The scanner runs in Google Play services, which holds the camera
    // permission itself.
    debugDefaultTargetPlatformOverride = TargetPlatform.android;

    expect(
      await const DeviceCameraPermission().request(),
      CameraAccess.granted,
    );
    expect(calls, isEmpty);
  });
}
