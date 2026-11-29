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
}
