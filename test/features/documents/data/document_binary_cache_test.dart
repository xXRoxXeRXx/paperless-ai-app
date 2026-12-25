import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/features/documents/data/document_binary_cache.dart';

import '../../../support/fake_app_cache.dart';

void main() {
  test('keeps the keys devices already hold files under', () {
    expect(DocumentBinaryCache.fileKey(42), 'file/42');
    expect(DocumentBinaryCache.thumbnailKey(42), 'thumb/42');
  });

  test('removes the file and thumbnail of one Document only', () async {
    final cache = FakeAppCache();
    for (final key in ['file/1', 'thumb/1', 'file/2', 'thumb/2']) {
      await cache.write(key, Uint8List.fromList([1]));
    }

    await cache.removeDocumentBinaries(1);

    expect(cache.entries.keys, unorderedEquals(['file/2', 'thumb/2']));
  });

  group('refreshDocumentBinaries', () {
    final oldBytes = Uint8List.fromList([1]);
    final file = Uint8List.fromList([2]);
    final thumbnail = Uint8List.fromList([3]);
    late FakeAppCache cache;

    setUp(() {
      cache = FakeAppCache();
      cache.entries['file/1'] = oldBytes;
      cache.entries['thumb/1'] = oldBytes;
    });

    test('puts the file and thumbnail read again in place of the old '
        'ones', () async {
      final result = await cache.refreshDocumentBinaries(
        1,
        fetchFile: () async => InstanceBinary(bytes: file),
        fetchThumbnail: () async => InstanceBinary(bytes: thumbnail),
      );

      expect(result, file);
      expect(cache.entries, {'file/1': file, 'thumb/1': thumbnail});
    });

    test('returns the file when only the thumbnail cannot be read, and '
        'drops the old thumbnail', () async {
      final result = await cache.refreshDocumentBinaries(
        1,
        fetchFile: () async => InstanceBinary(bytes: file),
        fetchThumbnail: () async => throw Exception('no thumbnail'),
      );

      expect(result, file);
      expect(cache.entries, {'file/1': file});
    });

    test('returns nothing when the file cannot be read, and leaves the '
        'thumbnail for later', () async {
      var thumbnailReads = 0;
      final result = await cache.refreshDocumentBinaries(
        1,
        fetchFile: () async => throw Exception('no file'),
        fetchThumbnail: () async {
          thumbnailReads++;
          return InstanceBinary(bytes: thumbnail);
        },
      );

      expect(result, isNull);
      expect(thumbnailReads, 0);
      expect(cache.entries, isEmpty);
    });
  });
}
