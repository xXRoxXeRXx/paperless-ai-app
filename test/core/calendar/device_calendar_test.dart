import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/calendar/device_calendar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('paperless_ai/calendar');
  const calendar = DeviceCalendarChannel();

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test(
    'on Android, invokes paperless_ai/calendar addEvent with event data',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      MethodCall? received;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            received = call;
            return true;
          });

      final start = DateTime.utc(2026, 12, 31);
      final end = DateTime.utc(2027, 1, 1);
      final result = await calendar.addEvent(
        DeviceCalendarEvent(
          title: 'Pay invoice',
          description: 'From the Document: Invoice',
          start: start,
          end: end,
          allDay: true,
        ),
      );

      expect(result, isTrue);
      expect(received?.method, 'addEvent');
      expect(received?.arguments, {
        'title': 'Pay invoice',
        'description': 'From the Document: Invoice',
        'beginTime': start.millisecondsSinceEpoch,
        'endTime': end.millisecondsSinceEpoch,
        'allDay': true,
      });
    },
  );

  test('on iOS, returns false without calling the Android channel', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    var called = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          called = true;
          return true;
        });

    final result = await calendar.addEvent(
      DeviceCalendarEvent(
        title: 'Dentist',
        description: 'From the Document: Letter',
        start: DateTime(2026, 11, 27, 9, 30),
        end: DateTime(2026, 11, 27, 10, 30),
        allDay: false,
      ),
    );

    expect(result, isFalse);
    expect(called, isFalse);
  });
}
