import 'dart:async';
import 'dart:convert';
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

    /// Tries to hold 'upload-send'. When the age of the lock file [fileName]
    /// is read for the [nth] time, the file is gone, and [recreate] runs
    /// before the caller learns so.
    Future<AppLockLease?> tryHoldWhileRecreated(
      String fileName, {
      required int nth,
      required Future<void> Function() recreate,
    }) {
      final outside = Zone.current;
      var reads = 0;
      return IOOverrides.runWithIOOverrides(
        () => locks().tryHold('upload-send'),
        _LastModifiedHook((file) async {
          if (!file.path.endsWith('${Platform.pathSeparator}$fileName')) return;
          if (++reads != nth) return;
          await file.delete();
          await outside.run(recreate);
          throw PathNotFoundException(file.path, const OSError());
        }),
      );
    }

    test('a lock released and taken again during the takeover stays with '
        'its new holder', () async {
      abandon('upload-send', ago: const Duration(minutes: 3));
      AppLockLease? other;

      final mine = await tryHoldWhileRecreated(
        'upload-send.lock',
        nth: 2,
        recreate: () async => other = await locks().tryHold('upload-send'),
      );

      expect(other, isNotNull);
      expect(mine, isNull);
      expect(await locks().tryHold('upload-send'), isNull);
      await other!.release();
      expect(await locks().tryHold('upload-send'), isNotNull);
    });

    test('a takeover guard released and taken again is left alone', () async {
      abandon('upload-send', ago: const Duration(minutes: 3));
      final guard = File(
        '${dir.path}${Platform.pathSeparator}upload-send.lock.takeover',
      )..writeAsStringSync('first-taker');

      final mine = await tryHoldWhileRecreated(
        'upload-send.lock.takeover',
        nth: 1,
        recreate: () async => guard.writeAsStringSync('second-taker'),
      );

      expect(mine, isNull);
      expect(guard.readAsStringSync(), 'second-taker');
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
      final started = Completer<void>();
      final first = Completer<void>();

      final one = a.hold('store', () async {
        order.add('one starts');
        started.complete();
        await first.future;
        order.add('one ends');
      });
      // However long a busy machine takes to create the lock file.
      await started.future;
      final two = b.hold('store', () async => order.add('two'));
      // Time for a few tries, which must all find the lock held.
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

    /// Runs [body] while creating a lock file fails as on a full device,
    /// as long as [fails] says so for the file's path.
    Future<T> onFullDevice<T>(
      Future<T> Function() body, {
      bool Function(String path)? fails,
    }) => IOOverrides.runWithIOOverrides(
      body,
      _CreateHook((file) {
        if (fails?.call(file.path) ?? true) {
          throw FileSystemException(
            'Cannot create file',
            file.path,
            const OSError('No space left on device', 28),
          );
        }
      }),
    );

    FileAppLocks impatient() => FileAppLocks(
      directory: () async => dir,
      retryEvery: const Duration(milliseconds: 5),
      maxFailures: 5,
    );

    final throwsUnavailable = throwsA(
      isA<AppLockUnavailable>().having(
        (e) => e.cause.osError?.errorCode,
        'OS error',
        28,
      ),
    );

    test('hold ends with an error when the lock file cannot be '
        'created', () async {
      var ran = false;

      await onFullDevice(
        () => expectLater(
          impatient().hold('store', () async => ran = true),
          throwsUnavailable,
        ),
      );

      expect(ran, isFalse);
    });

    test('hold ends with an error when a stale lock cannot be taken '
        'over', () async {
      abandon('store', ago: const Duration(minutes: 3));

      await onFullDevice(
        () => expectLater(
          impatient().hold('store', () async {}),
          throwsUnavailable,
        ),
        fails: (path) => path.endsWith('.takeover'),
      );
    });

    test('hold goes on after a failure that does not last', () async {
      var failures = 0;

      final result = await onFullDevice(
        () => impatient().hold('store', () async => 'done'),
        fails: (_) => failures++ < 4,
      );

      expect(result, 'done');
    });

    test('hold waits for a held lock for longer than it takes to give up '
        'on failures', () async {
      final lease = await locks().tryHold('store');
      var ran = false;

      final waiting = impatient().hold('store', () async => ran = true);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(ran, isFalse);

      await lease!.release();
      await waiting;
      expect(ran, isTrue);
    });

    test('tryHold gives no lease when the lock file cannot be '
        'created', () async {
      expect(await onFullDevice(() => locks().tryHold('store')), isNull);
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

/// Runs [before] whenever the age of a file is read.
final class _LastModifiedHook extends IOOverrides {
  _LastModifiedHook(this.before);

  final Future<void> Function(File file) before;

  @override
  File createFile(String path) => _HookedFile(super.createFile(path), before);
}

/// Runs [before] whenever a file is created.
final class _CreateHook extends IOOverrides {
  _CreateHook(this.before);

  final void Function(File file) before;

  @override
  File createFile(String path) =>
      _HookedFile(super.createFile(path), (_) async {}, beforeCreate: before);
}

/// The parts of [File] that lock files use.
class _HookedFile implements File {
  _HookedFile(this._file, this._before, {this.beforeCreate});

  final File _file;
  final Future<void> Function(File file) _before;
  final void Function(File file)? beforeCreate;

  @override
  String get path => _file.path;

  @override
  Future<DateTime> lastModified() async {
    await _before(_file);
    return _file.lastModified();
  }

  @override
  Future<File> create({bool recursive = false, bool exclusive = false}) async {
    beforeCreate?.call(_file);
    return _file.create(recursive: recursive, exclusive: exclusive);
  }

  @override
  Future<File> writeAsString(
    String contents, {
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
    bool flush = false,
  }) => _file.writeAsString(
    contents,
    mode: mode,
    encoding: encoding,
    flush: flush,
  );

  @override
  Future<String> readAsString({Encoding encoding = utf8}) =>
      _file.readAsString(encoding: encoding);

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) =>
      _file.delete(recursive: recursive);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
