import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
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
}
