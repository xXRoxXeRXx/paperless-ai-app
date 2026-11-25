import 'dart:typed_data';

/// The file of one Document, as the Instance serves it: the archived PDF
/// when there is one, otherwise the original upload.
class DocumentFile {
  const DocumentFile({required this.bytes, required this.mimeType});

  /// Detects the type from the first bytes, so a cached file needs no
  /// stored type. Falls back to [contentType], then to a generic type.
  factory DocumentFile.fromBytes(Uint8List bytes, {String? contentType}) =>
      DocumentFile(
        bytes: bytes,
        mimeType: _sniff(bytes) ?? contentType ?? 'application/octet-stream',
      );

  final Uint8List bytes;
  final String mimeType;

  bool get isPdf => mimeType == 'application/pdf';

  bool get isImage => mimeType.startsWith('image/');

  /// The usual file extension for [mimeType], without the dot; null when
  /// it is not known.
  String? get extension => switch (mimeType) {
    'application/pdf' => 'pdf',
    'image/png' => 'png',
    'image/jpeg' => 'jpg',
    'image/gif' => 'gif',
    'image/webp' => 'webp',
    'image/tiff' => 'tiff',
    _ => null,
  };

  static String? _sniff(Uint8List b) {
    bool starts(List<int> magic, [int offset = 0]) {
      if (b.length < offset + magic.length) return false;
      for (var i = 0; i < magic.length; i++) {
        if (b[offset + i] != magic[i]) return false;
      }
      return true;
    }

    if (starts('%PDF-'.codeUnits)) return 'application/pdf';
    if (starts(const [0x89, 0x50, 0x4E, 0x47])) return 'image/png';
    if (starts(const [0xFF, 0xD8, 0xFF])) return 'image/jpeg';
    if (starts('GIF8'.codeUnits)) return 'image/gif';
    if (starts('RIFF'.codeUnits) && starts('WEBP'.codeUnits, 8)) {
      return 'image/webp';
    }
    if (starts(const [0x49, 0x49, 0x2A, 0x00]) ||
        starts(const [0x4D, 0x4D, 0x00, 0x2A])) {
      return 'image/tiff';
    }
    return null;
  }
}
