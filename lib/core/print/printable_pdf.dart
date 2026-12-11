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

  /// Whether a file of [mimeType] can be printed.
  static bool supports(String mimeType) =>
      mimeType == 'application/pdf' || _decoder(mimeType) != null;

  static img.Decoder? _decoder(String mimeType) => switch (mimeType) {
    'image/png' => img.PngDecoder(),
    'image/jpeg' => img.JpegDecoder(),
    'image/gif' => img.GifDecoder(),
    'image/webp' => img.WebPDecoder(),
    'image/tiff' => img.TiffDecoder(),
    _ => null,
  };

  /// Checks from its header, without decoding the pixels, that an image
  /// is what its type says, so a broken one fails before the print dialog
  /// opens. Throws a [FormatException] otherwise.
  void validate() {
    final decoder = _decoder(mimeType);
    if (decoder == null) return;
    img.DecodeInfo? info;
    try {
      info = decoder.startDecode(bytes);
    } catch (_) {
      info = null;
    }
    if (info == null || info.width <= 0 || info.height <= 0) {
      throw FormatException('Cannot read the image', mimeType);
    }
  }

  /// The PDF last built and the paper it was built for: the print dialog
  /// asks again for the same paper, but a PDF for paper no longer picked
  /// is not kept.
  ({PdfPageFormat format, Future<Uint8List> pdf})? _last;

  /// The PDF for paper of [format]. An image is converted off the UI
  /// isolate; throws a [FormatException] when it cannot be decoded.
  Future<Uint8List> build(PdfPageFormat format) {
    if (mimeType == 'application/pdf') return Future.value(bytes);
    final last = _last;
    if (last != null && last.format == format) return last.pdf;
    // Only these two cross into the isolate, not this object.
    final image = bytes;
    final type = mimeType;
    final pdf = Isolate.run(
      () => imageToPdf(image, mimeType: type, format: format),
    );
    _last = (format: format, pdf: pdf);
    return pdf;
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
/// TIFF, the first frame of any other type, upright and on white paper.
/// Decodes one page at a time. Throws a [FormatException] when it, or any
/// of its pages, cannot be decoded: no page is left out.
Iterable<pw.ImageProvider> imagePages(
  Uint8List bytes, {
  required String mimeType,
}) sync* {
  // A JPEG goes into the PDF as it is, without decoding and re-encoding;
  // the PDF library turns it upright.
  if (mimeType == 'image/jpeg') {
    yield pw.MemoryImage(bytes);
    return;
  }
  final frames = switch (mimeType) {
    'image/tiff' => _tiffPages(bytes),
    'image/png' => [_decoded(img.decodePng(bytes, frame: 0), mimeType)],
    'image/gif' => [_decoded(img.decodeGif(bytes, frame: 0), mimeType)],
    'image/webp' => [_decoded(img.decodeWebP(bytes, frame: 0), mimeType)],
    _ => throw FormatException('Not an image type to print', mimeType),
  };
  for (final frame in frames) {
    final upright = _upright(frame);
    yield pw.RawImage(
      bytes: flattenOntoWhite(upright),
      width: upright.width,
      height: upright.height,
    );
  }
}

img.Image _decoded(img.Image? image, String mimeType) =>
    image ?? (throw FormatException('Cannot decode the image', mimeType));

/// Every page of a TIFF, decoded one at a time, each with its own
/// Orientation tag, which the decoder does not apply.
Iterable<img.Image> _tiffPages(Uint8List bytes) sync* {
  const orientationTag = 0x0112;
  final decoder = img.TiffDecoder();
  final info = decoder.startDecode(bytes);
  if (info == null || info.images.isEmpty) {
    throw const FormatException('Cannot decode the image', 'image/tiff');
  }
  for (var i = 0; i < info.images.length; i++) {
    final page = decoder.decodeFrame(i);
    if (page == null) {
      throw FormatException('Cannot decode page ${i + 1}', 'image/tiff');
    }
    final orientation = info.images[i].tags[orientationTag]?.read()?.toInt();
    if (orientation != null) page.exif.imageIfd.orientation = orientation;
    yield page;
  }
}

/// [image] turned as its orientation says.
img.Image _upright(img.Image image) {
  final orientation = image.exif.imageIfd.orientation;
  return orientation == null || orientation == 1
      ? image
      : img.bakeOrientation(image);
}

/// The RGBA pixels of the first frame of [image] as printed on white
/// paper: transparent areas turn white, every pixel opaque.
Uint8List flattenOntoWhite(img.Image image) {
  final pixels = image
      .convert(format: img.Format.uint8, numChannels: 4, noAnimation: true)
      .toUint8List();
  for (var i = 0; i < pixels.length; i += 4) {
    final alpha = pixels[i + 3];
    if (alpha == 255) continue;
    final paper = 255 * (255 - alpha);
    for (var c = i; c < i + 3; c++) {
      pixels[c] = (pixels[c] * alpha + paper + 127) ~/ 255;
    }
    pixels[i + 3] = 255;
  }
  return pixels;
}
