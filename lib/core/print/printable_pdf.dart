import 'dart:isolate';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// A file as a PDF the print dialog can take: a PDF as it is, an image
/// wrapped in one, each page scaled to fit the paper.
///
/// A multi-page TIFF gives one page per frame; an animated GIF, PNG or
/// WebP gives its first frame.
class PrintablePdf {
  PrintablePdf({required this.bytes, required this.mimeType})
    : assert(supports(mimeType), 'Not printable: $mimeType');

  final Uint8List bytes;
  final String mimeType;

  static const _imageTypes = {
    'image/png',
    'image/jpeg',
    'image/gif',
    'image/webp',
    'image/tiff',
  };

  /// Whether a file of [mimeType] can be printed.
  static bool supports(String mimeType) =>
      mimeType == 'application/pdf' || _imageTypes.contains(mimeType);

  final _built = <PdfPageFormat, Future<Uint8List>>{};

  /// The PDF for paper of [format]. An image is converted off the UI
  /// isolate, once per format; throws a [FormatException] when it cannot
  /// be decoded.
  Future<Uint8List> build(PdfPageFormat format) {
    if (mimeType == 'application/pdf') return Future.value(bytes);
    // Only these two cross into the isolate, not this object.
    final image = bytes;
    final type = mimeType;
    return _built[format] ??= Isolate.run(
      () => imageToPdf(image, mimeType: type, format: format),
    );
  }
}

/// [bytes], an image of [mimeType], as a PDF with one page per frame for a
/// TIFF and the first frame only for any other type, each scaled to fit
/// [format]. Throws a [FormatException] when it cannot be decoded.
Future<Uint8List> imageToPdf(
  Uint8List bytes, {
  required String mimeType,
  required PdfPageFormat format,
}) {
  final document = pw.Document();
  for (final page in imagePages(bytes, mimeType: mimeType)) {
    document.addPage(
      pw.Page(
        pageFormat: format,
        build: (_) =>
            pw.SizedBox.expand(child: pw.Image(page, fit: pw.BoxFit.contain)),
      ),
    );
  }
  return document.save();
}

/// The pages to print of [bytes], an image of [mimeType]: every frame of a
/// TIFF, the first frame of any other type. Throws a [FormatException]
/// when it cannot be decoded.
List<pw.ImageProvider> imagePages(Uint8List bytes, {required String mimeType}) {
  // A JPEG goes into the PDF as it is, without decoding and re-encoding.
  if (mimeType == 'image/jpeg') return [pw.MemoryImage(bytes)];
  final decoded = switch (mimeType) {
    'image/tiff' => img.decodeTiff(bytes),
    'image/png' => img.decodePng(bytes, frame: 0),
    'image/gif' => img.decodeGif(bytes, frame: 0),
    'image/webp' => img.decodeWebP(bytes, frame: 0),
    _ => null,
  };
  if (decoded == null) {
    throw FormatException('Cannot decode the image', mimeType);
  }
  return [
    for (final frame in decoded.frames)
      pw.RawImage(
        bytes: frame
            .convert(format: img.Format.uint8, numChannels: 4, alpha: 255)
            .toUint8List(),
        width: frame.width,
        height: frame.height,
      ),
  ];
}
