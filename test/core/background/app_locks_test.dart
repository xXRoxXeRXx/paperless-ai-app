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

    /// Leaves the lock [name] as a killed holder does: held, and last kept
    /// alive [ago].
    void abandon(String name, {required Duration ago}) {
      File('${dir.path}${Platform.pathSeparator}$name.lock')
        ..writeAsStringSync('killed-holder')
        ..setLastModifiedSync(DateTime.now().subtract(ago));
    }

    test('a lock its holder never gave back counts as free once '
        'stale', () async {
      final next = locks();
      abandon('upload-send', ago: const Duration(minutes: 1));
      expect(await next.tryHold('upload-send'), isNull);

      abandon('upload-send', ago: const Duration(minutes: 3));
      expect(await next.tryHold('upload-send'), isNotNull);
    });

    test('a held lock is kept alive by itself, however long its holder '
        'works', () async {
      const staleAfter = Duration(milliseconds: 1200);
      final lease = await locks(staleAfter: staleAfter).tryHold('upload-send');
      expect(lease, isNotNull);

      await Future<void>.delayed(staleAfter * 2);

      expect(
        await locks(staleAfter: staleAfter).tryHold('upload-send'),
        isNull,
      );
      await lease!.release();
    });

    test('of two that find a lock stale, only one takes it over', () async {
      abandon('upload-send', ago: const Duration(minutes: 3));

      final leases = await Future.wait([
        for (var i = 0; i < 5; i++) locks().tryHold('upload-send'),
      ]);

      expect(leases.nonNulls, hasLength(1));
    });

    test('a holder whose lock was taken over leaves the new holder\'s '
        'lock alone', () async {
      const staleAfter = Duration(milliseconds: 1200);
      final first = await locks(staleAfter: staleAfter).tryHold('upload-send');
      // The first holder was frozen: its lock looks abandoned.
      final file = File('${dir.path}${Platform.pathSeparator}upload-send.lock');
      file.setLastModifiedSync(DateTime.now().subtract(staleAfter * 3));
      final second = await locks(staleAfter: staleAfter).tryHold('upload-send');
      expect(second, isNotNull);

      await first!.release();

      expect(file.existsSync(), isTrue);
      expect(
        await locks(staleAfter: staleAfter).tryHold('upload-send'),
        isNull,
      );
      await second!.release();
      expect(file.existsSync(), isFalse);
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
