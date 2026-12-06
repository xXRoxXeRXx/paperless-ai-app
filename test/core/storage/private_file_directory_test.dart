import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/storage/private_file_directory.dart';

void main() {
  late Directory root;
  late Directory target;
  late List<String> excluded;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('private_files_test');
    target = Directory('${root.path}${Platform.pathSeparator}store');
    excluded = [];
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  PrivateFileDirectory directory({
    Future<void> Function(Directory directory)? excludeFromBackup,
  }) => PrivateFileDirectory(
    () async => target,
    excludeFromBackup:
        excludeFromBackup ?? (dir) async => excluded.add(dir.path),
  );

  test('a write creates the directory and keeps it out of backups', () async {
    final files = directory();

    await files.run((f) => f.writeString('a.json', '{}'));

    expect(await target.exists(), isTrue);
    expect(excluded, [target.path]);
    expect(await files.run((f) => f.readString('a.json')), '{}');
  });

  test('every write excludes the directory again, as clear deletes the '
      'exclusion with it', () async {
    final files = directory();

    await files.run((f) => f.writeString('a.json', '1'));
    await files.run((f) => f.clear());
    await files.run((f) => f.writeString('a.json', '2'));

    expect(excluded, [target.path, target.path]);
  });

  test('a failing backup exclusion does not keep the data from being '
      'written', () async {
    for (final failure in [
      PlatformException(code: 'unavailable'),
      MissingPluginException(),
    ]) {
      final files = directory(excludeFromBackup: (_) async => throw failure);

      await files.run((f) => f.writeString('a.json', 'kept'));

      expect(await files.run((f) => f.readString('a.json')), 'kept');
    }
  });

  test('any other exclusion failure is thrown', () async {
    final files = directory(
      excludeFromBackup: (_) async => throw StateError('broken'),
    );

    await expectLater(
      files.run((f) => f.writeString('a.json', 'x')),
      throwsStateError,
    );
  });

  test('writes replace the file whole and leave no temporary file', () async {
    final files = directory();

    await files.run((f) => f.writeString('a.json', 'first'));
    await files.run((f) => f.writeBytes('a.json', utf8.encode('second')));

    expect(await files.run((f) => f.readString('a.json')), 'second');
    expect(target.listSync().map((e) => e.uri.pathSegments.last), ['a.json']);
  });

  test('a failed stream write keeps the earlier file and removes the '
      'temporary one', () async {
    final files = directory();
    await files.run((f) => f.writeString('a.bin', 'earlier'));

    await expectLater(
      files.run(
        (f) => f.writeStream(
          'a.bin',
          Stream.fromFutures([
            Future.value([1, 2]),
            Future.error(const FileSystemException('source gone')),
          ]),
        ),
      ),
      throwsA(isA<FileSystemException>()),
    );

    expect(await files.run((f) => f.readString('a.bin')), 'earlier');
    expect(target.listSync(), hasLength(1));
  });

  test('a stream write returns how many bytes it wrote', () async {
    final files = directory();

    final written = await files.run(
      (f) => f.writeStream('a.bin', Stream.value([1, 2, 3])),
    );

    expect(written, 3);
    expect(await files.run((f) => f.readBytes('a.bin')), [1, 2, 3]);
  });

  test('lists the files with a suffix, none while the directory is '
      'missing', () async {
    final files = directory();
    expect(await files.run((f) => f.list(suffix: '.json')), isEmpty);

    await files.run((f) async {
      await f.writeString('a.json', '');
      await f.writeString('b.bin', '');
    });

    final listed = await files.run((f) => f.list(suffix: '.json'));
    expect(listed.map((e) => e.uri.pathSegments.last), ['a.json']);
  });

  test('reading or deleting a missing file is no error', () async {
    final files = directory();

    expect(await files.run((f) => f.readString('missing')), isNull);
    expect(await files.run((f) => f.readBytes('missing')), isNull);
    await files.run((f) => f.delete('missing'));
    await files.run((f) => f.clear());
  });

  test('a file that is no UTF-8 still reads as text', () async {
    final files = directory();
    await files.run((f) => f.writeBytes('a.json', [0x7b, 0xff, 0x7d]));

    expect(await files.run((f) => f.readString('a.json')), '{�}');
  });

  test('runs operations one after another in the order they came', () async {
    final files = directory();
    final order = <String>[];
    final gate = Completer<void>();

    final first = files.run((f) async {
      await gate.future;
      order.add('first');
    });
    final second = files.run((f) async => order.add('second'));
    gate.complete();
    await Future.wait([first, second]);

    expect(order, ['first', 'second']);
  });

  test('a failing operation does not stall the next one', () async {
    final files = directory();

    await expectLater(
      files.run<void>((f) async => throw StateError('boom')),
      throwsStateError,
    );

    expect(await files.run((f) async => 'next'), 'next');
  });
}
