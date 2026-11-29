import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/storage/serial_queue.dart';

void main() {
  test('runs operations one at a time in submission order', () async {
    final queue = SerialQueue();
    final firstDone = Completer<void>();
    final events = <String>[];

    final first = queue.run(() async {
      events.add('first:start');
      await firstDone.future;
      events.add('first:end');
      return 1;
    });
    final second = queue.run(() async {
      events.add('second:start');
      return 2;
    });

    await Future<void>.delayed(Duration.zero);
    expect(events, ['first:start']);

    firstDone.complete();
    expect(await Future.wait([first, second]), [1, 2]);
    expect(events, ['first:start', 'first:end', 'second:start']);
  });

  test('continues running later operations after an error', () async {
    final queue = SerialQueue();

    final failing = queue.run<int>(() async => throw StateError('boom'));
    final next = queue.run(() async => 42);

    await expectLater(failing, throwsA(isA<StateError>()));
    expect(await next, 42);
  });
}
