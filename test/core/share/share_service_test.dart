import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/share/share_service.dart';

void main() {
  late Directory root;
  late Directory shared;
  late DeviceShareService service;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('share_test');
    shared = Directory('${root.path}${Platform.pathSeparator}shared');
    service = DeviceShareService(directory: () async => shared);
  });
  tearDown(() => root.delete(recursive: true));

  SharedFile file(String name) => SharedFile(
    bytes: Uint8List.fromList([1, 2, 3]),
    name: name,
    mimeType: 'application/pdf',
  );

  test('writes a plain name inside the shared folder', () async {
    final out = await service.write(file('Invoice.pdf'));
    expect(
      await out.parent.resolveSymbolicLinks(),
      await shared.resolveSymbolicLinks(),
    );
    expect(await out.readAsBytes(), [1, 2, 3]);
  });

  for (final name in [
    '../evil.pdf',
    r'..\evil.pdf',
    'a/../../evil.pdf',
    '/etc/passwd',
    'doc.pdf/../../../evil',
  ]) {
    test('keeps "$name" inside the shared folder', () async {
      final out = await service.write(file(name));
      expect(
        await out.parent.resolveSymbolicLinks(),
        await shared.resolveSymbolicLinks(),
      );
      expect(
        File('${root.path}${Platform.pathSeparator}evil.pdf').existsSync(),
        isFalse,
      );
    });
  }

  for (final name in ['', '.', '..', '...']) {
    test('rejects the name "$name"', () async {
      expect(
        () => service.write(file(name)),
        throwsA(isA<FileSystemException>()),
      );
    });
  }

  group('save', () {
    String? savedName;
    late DeviceShareService savingService;

    setUp(() {
      savedName = null;
      savingService = DeviceShareService(
        directory: () async => shared,
        savePicker:
            ({required fileName, required bytes, required mimeType}) async {
              savedName = fileName;
              return true;
            },
      );
    });

    test('offers the name reduced to a plain file name', () async {
      expect(await savingService.save(file('../dir/In:voice\x01.pdf')), isTrue);
      expect(savedName, 'In_voice_.pdf');
    });

    test('rejects a name with nothing left', () async {
      await expectLater(
        savingService.save(file('../..')),
        throwsA(isA<FileSystemException>()),
      );
      expect(savedName, isNull);
    });
  });

  test('clear removes the shared folder and its handed-over file', () async {
    final out = await service.write(file('Invoice.pdf'));
    expect(out.existsSync(), isTrue);

    await service.clear();

    expect(out.existsSync(), isFalse);
    expect(shared.existsSync(), isFalse);
  });

  test('clear succeeds when the shared folder does not exist', () async {
    expect(shared.existsSync(), isFalse);

    await service.clear();

    expect(shared.existsSync(), isFalse);
  });

  group('createTempFile and saveFile', () {
    test(
      'createTempFile sanitizes name and stays inside shared downloads folder',
      () async {
        final temp = await service.createTempFile(
          '../documents-2026-12-01.zip',
        );
        final downloads = Directory(
          '${shared.path}${Platform.pathSeparator}downloads',
        );
        expect(
          await temp.parent.resolveSymbolicLinks(),
          await downloads.resolveSymbolicLinks(),
        );
        expect(temp.path.endsWith('documents-2026-12-01.zip'), isTrue);
      },
    );

    test(
      'saveFile hands file to saver and deletes temp file on success',
      () async {
        String? savedName;
        Uint8List? savedBytes;
        String? savedMime;
        final savingService = DeviceShareService(
          directory: () async => shared,
          savePicker:
              ({required fileName, required bytes, required mimeType}) async {
                savedName = fileName;
                savedBytes = bytes;
                savedMime = mimeType;
                return true;
              },
        );
        final temp = await savingService.createTempFile('archive.zip');
        await temp.writeAsBytes([0x50, 0x4B, 0x05, 0x06]);

        final saved = await savingService.saveFile(
          temp,
          name: 'documents-2026-12-01.zip',
          mimeType: 'application/zip',
        );

        expect(saved, isTrue);
        expect(savedName, 'documents-2026-12-01.zip');
        expect(savedBytes, [0x50, 0x4B, 0x05, 0x06]);
        expect(savedMime, 'application/zip');
        expect(temp.existsSync(), isFalse);
      },
    );

    test('saveFile streams the file where the platform saves from a stream, '
        'without the in-memory saver', () async {
      String? savedName;
      final received = <int>[];
      var bytesSaverCalled = false;
      final streamingService = DeviceShareService(
        directory: () async => shared,
        savePicker:
            ({required fileName, required bytes, required mimeType}) async {
              bytesSaverCalled = true;
              return true;
            },
        saveStreamPicker:
            ({required fileName, required data, required mimeType}) async {
              savedName = fileName;
              await for (final chunk in data) {
                received.addAll(chunk);
              }
              return true;
            },
        maxInMemorySaveBytes: 1,
      );
      final temp = await streamingService.createTempFile('archive.zip');
      final content = List<int>.generate(200000, (i) => i % 251);
      await temp.writeAsBytes(content);

      final saved = await streamingService.saveFile(
        temp,
        name: '../documents.zip',
        mimeType: 'application/zip',
      );

      expect(saved, isTrue);
      expect(bytesSaverCalled, isFalse);
      expect(savedName, 'documents.zip');
      expect(received, content);
      expect(temp.existsSync(), isFalse);
    });

    test('saveFile refuses a file too large to read into memory, before the '
        'dialog, and deletes it', () async {
      var saverCalled = false;
      final limitedService = DeviceShareService(
        directory: () async => shared,
        savePicker:
            ({required fileName, required bytes, required mimeType}) async {
              saverCalled = true;
              return true;
            },
        maxInMemorySaveBytes: 3,
      );
      final temp = await limitedService.createTempFile('big.zip');
      await temp.writeAsBytes([1, 2, 3, 4]);

      await expectLater(
        limitedService.saveFile(
          temp,
          name: 'big.zip',
          mimeType: 'application/zip',
        ),
        throwsA(isA<SaveTooLargeError>().having((e) => e.length, 'length', 4)),
      );
      expect(saverCalled, isFalse);
      expect(temp.existsSync(), isFalse);
    });

    test(
      'saveFile deletes temp file even when user cancels or saver throws',
      () async {
        final cancellingService = DeviceShareService(
          directory: () async => shared,
          savePicker: ({
            required fileName,
            required bytes,
            required mimeType,
          }) async => false,
        );
        final temp1 = await cancellingService.createTempFile('c1.zip');
        await temp1.writeAsBytes([1, 2, 3]);

        expect(
          await cancellingService.saveFile(
            temp1,
            name: 'c1.zip',
            mimeType: 'application/zip',
          ),
          isFalse,
        );
        expect(temp1.existsSync(), isFalse);

        final failingService = DeviceShareService(
          directory: () async => shared,
          savePicker: ({
            required fileName,
            required bytes,
            required mimeType,
          }) async => throw const FileSystemException('disk full'),
        );
        final temp2 = await failingService.createTempFile('c2.zip');
        await temp2.writeAsBytes([4, 5, 6]);

        await expectLater(
          failingService.saveFile(
            temp2,
            name: 'c2.zip',
            mimeType: 'application/zip',
          ),
          throwsA(isA<FileSystemException>()),
        );
        expect(temp2.existsSync(), isFalse);
      },
    );
  });
}
