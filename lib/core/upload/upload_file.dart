import 'dart:io';
import 'dart:typed_data';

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

  /// The kinds of file the app uploads.
  bool get isPdfOrImage => isPdf || mimeType.startsWith('image/');

  /// Extensions of the files the app offers to upload: PDFs and images.
  static const supportedExtensions = [
    'pdf', 'png', 'jpg', 'jpeg', 'tif', 'tiff', 'webp', 'gif', 'heic', //
  ];

  /// The type of a file named [name]: that of a PDF or image, else the
  /// generic `application/octet-stream`.
  static String typeOf(String name) =>
      mimeTypeFor(name) ?? 'application/octet-stream';

  /// The type of a PDF or image named [name]; null for anything else.
  static String? mimeTypeFor(String name) {
    final dot = name.lastIndexOf('.');
    if (dot < 0) return null;
    return switch (name.substring(dot + 1).toLowerCase()) {
      'pdf' => 'application/pdf',
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      'tif' || 'tiff' => 'image/tiff',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      'heic' => 'image/heic',
      _ => null,
    };
  }
}
