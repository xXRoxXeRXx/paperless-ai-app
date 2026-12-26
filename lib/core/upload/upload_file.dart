import 'dart:io';

import 'package:flutter/foundation.dart';

/// A file on its way to the upload form, from any source on the device:
/// the file picker, the share menu or a camera scan.
///
/// It is read only while it is sent, and can be read again for a retry.
class UploadFile {
  UploadFile({
    required this.name,
    required this.mimeType,
    required this.length,
    required this._openRead,
  });

  /// A file held in memory, such as a scan assembled into a PDF. The type
  /// follows the extension of [name] unless [mimeType] is given.
  factory UploadFile.fromBytes(
    Uint8List bytes, {
    required String name,
    String? mimeType,
  }) => UploadFile(
    name: name,
    mimeType: mimeType ?? typeOf(name),
    length: bytes.length,
    openRead: () => Stream.value(bytes),
  );

  /// A file on disk, such as one another app shared. [name] defaults to
  /// the file's own name.
  static Future<UploadFile> fromPath(
    String path, {
    String? name,
    String? mimeType,
  }) async {
    final file = File(path);
    final length = await file.length();
    final fileName = name ?? file.uri.pathSegments.last;
    return UploadFile(
      name: fileName,
      mimeType: mimeType ?? typeOf(fileName),
      length: length,
      openRead: file.openRead,
    );
  }

  /// File name with extension, for example `Letter.pdf`.
  final String name;

  /// For example `application/pdf` or `image/jpeg`.
  final String mimeType;

  /// Size in bytes.
  final int length;

  final Stream<List<int>> Function() _openRead;

  /// The file's bytes, from the start; each call reads it anew.
  Stream<List<int>> openRead() => _openRead();

  bool get isPdf => mimeType == 'application/pdf';

  /// Whether the app uploads a file of this type: one that Paperless-AI or
  /// Paperless-ngx can store. Whether the Instance takes it (Office files
  /// need its Office converter or Tika) is for the Instance to say.
  bool get isUploadable =>
      mimeType.startsWith('image/') || _uploadableTypes.contains(mimeType);

  /// The type of each file extension the app uploads: the union of what
  /// Paperless-AI and Paperless-ngx store.
  static const _typesByExtension = {
    'pdf': 'application/pdf',
    // Images
    'png': 'image/png',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'tif': 'image/tiff',
    'tiff': 'image/tiff',
    'webp': 'image/webp',
    'gif': 'image/gif',
    'bmp': 'image/bmp',
    'heic': 'image/heic',
    // Text
    'txt': 'text/plain',
    'md': 'text/markdown',
    'csv': 'text/csv',
    'tsv': 'text/tab-separated-values',
    'html': 'text/html',
    'htm': 'text/html',
    // E-mail
    'eml': 'message/rfc822',
    // Office and OpenDocument
    'docx': _docx,
    'doc': 'application/msword',
    'xlsx': _xlsx,
    'xls': 'application/vnd.ms-excel',
    'pptx': _pptx,
    'ppt': 'application/vnd.ms-powerpoint',
    'odt': 'application/vnd.oasis.opendocument.text',
    'ods': 'application/vnd.oasis.opendocument.spreadsheet',
    'odp': 'application/vnd.oasis.opendocument.presentation',
    'rtf': 'application/rtf',
  };

  static const _docx =
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
  static const _xlsx =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
  static const _pptx =
      'application/vnd.openxmlformats-officedocument.presentationml.presentation';

  /// Types other apps may give an uploadable file besides those of
  /// [_typesByExtension].
  static const _aliasTypes = {'text/rtf'};

  static final _uploadableTypes = {..._typesByExtension.values, ..._aliasTypes};

  /// Extensions of the files the app offers to upload.
  static final supportedExtensions = List<String>.unmodifiable(
    _typesByExtension.keys,
  );

  /// The MIME types of the files the app uploads, each once, images
  /// included one by one: what other apps may hand over. The Android
  /// manifest lists them by hand; its test checks them against these.
  static final mimeTypes = List<String>.unmodifiable(_uploadableTypes);

  /// The type of a file named [name]: that of an uploadable file, else the
  /// generic `application/octet-stream`.
  static String typeOf(String name) =>
      mimeTypeFor(name) ?? 'application/octet-stream';

  /// The usual extension, without the dot, of an uploadable file of type
  /// [mimeType]; null for anything else.
  static String? extensionFor(String mimeType) {
    for (final MapEntry(:key, :value) in _typesByExtension.entries) {
      if (value == mimeType) return key;
    }
    return null;
  }

  /// The type of an uploadable file named [name]; null for anything else.
  static String? mimeTypeFor(String name) {
    final dot = name.lastIndexOf('.');
    if (dot < 0) return null;
    return _typesByExtension[name.substring(dot + 1).toLowerCase()];
  }
}
