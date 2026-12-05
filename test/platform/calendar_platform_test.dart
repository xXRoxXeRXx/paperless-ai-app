import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Android hands calendar dates to the device calendar via ACTION_INSERT',
    () {
      final activity = File(
        'android/app/src/main/kotlin/io/github/xxroxxerxx/paperless_ai/'
        'MainActivity.kt',
      ).readAsStringSync();

      expect(activity, contains('"paperless_ai/calendar"'));
      expect(activity, contains('Intent.ACTION_INSERT'));
      expect(activity, contains('CalendarContract.Events.CONTENT_URI'));
      expect(activity, contains('CalendarContract.EXTRA_EVENT_BEGIN_TIME'));
      expect(activity, contains('CalendarContract.EXTRA_EVENT_END_TIME'));
      expect(activity, contains('CalendarContract.EXTRA_EVENT_ALL_DAY'));
      expect(activity, contains('CalendarContract.Events.TITLE'));
      expect(activity, contains('CalendarContract.Events.DESCRIPTION'));
      expect(activity, contains('ActivityNotFoundException'));
    },
  );
}
