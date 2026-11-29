import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/documents/data/document_detail.dart';
import 'package:paperless_ai/features/documents/data/document_file.dart';
import 'package:paperless_ai/features/documents/presentation/document_detail_controller.dart';

void main() {
  DocumentFile docFile({String? ext}) => DocumentFile(
    bytes: Uint8List(0),
    mimeType: ext == 'pdf' ? 'application/pdf' : 'application/octet-stream',
  );

  String name(String? original, {String? ext, String title = 'Title'}) =>
      sharedDocumentFile(
        file: docFile(ext: ext),
        fallbackName: 'Document-42',
        detail: DocumentDetail(id: 1, title: title, originalFileName: original),
      ).name;

  test('uses the served extension', () {
    expect(name('scan.png', ext: 'pdf'), 'scan.pdf');
  });

  test('falls back to a clean original extension', () {
    expect(name('scan.png'), 'scan.png');
  });

  test('drops an extension with path traversal', () {
    final result = name('doc.pdf/../../../evil');
    expect(result, isNot(contains('/')));
  });

  test('drops an extension with other characters', () {
    expect(name('doc.p df'), isNot(contains(' ')));
    expect(name('doc.waytoolongextension'), 'doc');
  });

  test('replaces dot-only base names with the fallback', () {
    expect(name('..'), 'Document-42');
    expect(name('.', ext: 'pdf'), 'Document-42.pdf');
  });
}
