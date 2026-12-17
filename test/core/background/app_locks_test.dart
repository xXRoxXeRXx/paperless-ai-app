import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/background/app_locks.dart';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('locks'));
  tearDown(() => dir.deleteSync(recursive: true));

  FileAppLocks locks({Duration staleAfter = const Duration(minutes: 2)}) =>
      FileAppLocks(directory: () async => dir, staleAfter: staleAfter);

  group('FileAppLocks', () {
    test('only one holder at a time, across instances as across '
        'isolates', () async {
      final app = locks();
      final background = locks();

      final lease = await app.tryHold('upload-send');
      expect(lease, isNotNull);
      expect(await background.tryHold('upload-send'), isNull);
      expect(await background.tryHold('other'), isNotNull);

      await lease!.release();
      expect(await background.tryHold('upload-send'), isNotNull);
    });

    test('a lock its holder never gave back counts as free once '
        'stale', () async {
      final killed = locks(staleAfter: const Duration(milliseconds: 50));
      await killed.tryHold('upload-send');
      final next = locks(staleAfter: const Duration(milliseconds: 50));
      expect(await next.tryHold('upload-send'), isNull);

      await Future<void>.delayed(const Duration(milliseconds: 1100));

      expect(await next.tryHold('upload-send'), isNotNull);
    });

    test('hold waits for the lock, runs one action at a time and gives it '
        'back, also when the action fails', () async {
      final a = locks();
      final b = locks();
      final order = <String>[];
      final first = Completer<void>();

      final one = a.hold('store', () async {
        order.add('one starts');
        await first.future;
        order.add('one ends');
      });
      await Future<void>.delayed(const Duration(milliseconds: 30));
      final two = b.hold('store', () async => order.add('two'));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(order, ['one starts']);

      first.complete();
      await Future.wait([one, two]);
      expect(order, ['one starts', 'one ends', 'two']);

      await expectLater(
        a.hold('store', () async => throw StateError('broken')),
        throwsStateError,
      );
      expect(await b.tryHold('store'), isNotNull);
    });
  });

  group('InProcessAppLocks', () {
    test('hold runs one action at a time; tryHold says when held', () async {
      final locks = InProcessAppLocks();
      final release = Completer<void>();
      final order = <int>[];

      final one = locks.hold('x', () async {
        await release.future;
        order.add(1);
      });
      expect(await locks.tryHold('x'), isNull);
      final two = locks.hold('x', () async => order.add(2));
      release.complete();
      await Future.wait([one, two]);

      expect(order, [1, 2]);
      expect(locks.held, isEmpty);
    });
  });
}
