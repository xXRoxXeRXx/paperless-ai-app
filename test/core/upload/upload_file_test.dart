import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/upload/upload_file.dart';

UploadFile _named(String name, {String? mimeType}) =>
    UploadFile.fromBytes(Uint8List(1), name: name, mimeType: mimeType);

void main() {
  const docx =
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
  const xlsx =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
  const pptx =
      'application/vnd.openxmlformats-officedocument.presentationml.presentation';

  // What Paperless-AI and Paperless-ngx store, together (December 2026).
  const types = {
    'pdf': 'application/pdf',
    'png': 'image/png',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'tif': 'image/tiff',
    'tiff': 'image/tiff',
    'webp': 'image/webp',
    'gif': 'image/gif',
    'bmp': 'image/bmp',
    'heic': 'image/heic',
    'txt': 'text/plain',
    'md': 'text/markdown',
    'csv': 'text/csv',
    'tsv': 'text/tab-separated-values',
    'html': 'text/html',
    'htm': 'text/html',
    'eml': 'message/rfc822',
    'docx': docx,
    'doc': 'application/msword',
    'xlsx': xlsx,
    'xls': 'application/vnd.ms-excel',
    'pptx': pptx,
    'ppt': 'application/vnd.ms-powerpoint',
    'odt': 'application/vnd.oasis.opendocument.text',
    'ods': 'application/vnd.oasis.opendocument.spreadsheet',
    'odp': 'application/vnd.oasis.opendocument.presentation',
    'rtf': 'application/rtf',
  };

  test('every file type either Instance Type stores maps to its MIME type '
      'and is uploadable', () {
    for (final MapEntry(key: extension, value: type) in types.entries) {
      expect(
        UploadFile.mimeTypeFor('File.$extension'),
        type,
        reason: extension,
      );
      expect(
        UploadFile.mimeTypeFor('FILE.${extension.toUpperCase()}'),
        type,
        reason: '$extension in capitals',
      );
      expect(_named('File.$extension').isUploadable, isTrue, reason: extension);
    }
  });

  test('the file picker offers exactly these extensions', () {
    expect(UploadFile.supportedExtensions, unorderedEquals(types.keys));
  });

  test('the MIME types other apps may hand over are those of the table, '
      'plus RTF as text', () {
    expect(
      UploadFile.mimeTypes,
      unorderedEquals({...types.values, 'text/rtf'}),
    );
  });

  test('Outlook messages, archives and unknown files are not uploadable', () {
    for (final name in ['Mail.msg', 'Files.zip', 'Movie.mp4', 'README']) {
      expect(UploadFile.mimeTypeFor(name), isNull, reason: name);
      expect(UploadFile.typeOf(name), 'application/octet-stream');
      expect(_named(name).isUploadable, isFalse, reason: name);
    }
  });

  test('an image or RTF typed by the sending app is uploadable', () {
    expect(_named('Scan', mimeType: 'image/avif').isUploadable, isTrue);
    expect(_named('Letter', mimeType: 'text/rtf').isUploadable, isTrue);
    expect(_named('Movie', mimeType: 'video/mp4').isUploadable, isFalse);
  });
}
