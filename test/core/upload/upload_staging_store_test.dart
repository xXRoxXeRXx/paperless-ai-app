import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/upload/upload_file.dart';
import 'package:paperless_ai/core/upload/upload_staging_store.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('upload_staging_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  test('stages file bytes to disk, calls excludeFromBackup, reads back, '
      'deletes and clears', () async {
    var excluded = 0;
    final stagingDir = Directory('${tempDir.path}/upload_staging');
    final store = FileUploadStagingStore(
      directory: () async => stagingDir,
      excludeFromBackup: (_) async {
        excluded++;
      },
    );
    final source = UploadFile.fromBytes(
      Uint8List.fromList(utf8.encode('%PDF-1.4 test')),
      name: 'Bill.pdf',
    );

    final staged = await store.stage('item-1', source);

    expect(excluded, 1);
    expect(staged.name, 'Bill.pdf');
    expect(staged.mimeType, 'application/pdf');
    expect(staged.length, '%PDF-1.4 test'.length);
    expect(await store.exists(staged.path), isTrue);

    final opened = store.openStaged(staged);
    final readBytes = <int>[];
    await for (final chunk in opened.openRead()) {
      readBytes.addAll(chunk);
    }
    expect(utf8.decode(readBytes), '%PDF-1.4 test');

    await store.delete(staged.path);
    expect(await store.exists(staged.path), isFalse);

    final staged2 = await store.stage('item-2', source);
    expect(await store.exists(staged2.path), isTrue);
    await store.clear();
    expect(await stagingDir.exists(), isFalse);
  });
}
