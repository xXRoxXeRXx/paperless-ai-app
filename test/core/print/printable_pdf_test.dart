import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:paperless_ai/core/print/printable_pdf.dart';
import 'package:pdf/pdf.dart';

/// An uncompressed greyscale TIFF with one page per entry of [widths],
/// each [height] pixels tall. The `image` encoder writes one page only.
/// With [orientation], every page carries that Orientation tag.
Uint8List _multiPageTiff(List<int> widths, {int height = 2, int? orientation}) {
  final out = BytesBuilder();
  void u16(int v) => out.add([v & 0xFF, v >> 8]);
  void u32(int v) =>
      out.add([for (var i = 0; i < 4; i++) (v >> (8 * i)) & 0xFF]);
  void entry(int tag, int type, int value) {
    u16(tag);
    u16(type);
    u32(1);
    u32(value);
  }

  const short = 3;
  const long = 4;
  final entries = orientation == null ? 9 : 10;
  final ifdSize = 2 + entries * 12 + 4;

  out.add(ascii.encode('II'));
  u16(42);
  u32(8);
  var offset = 8;
  for (var page = 0; page < widths.length; page++) {
    final width = widths[page];
    final pixels = width * height;
    final dataOffset = offset + ifdSize;
    final next = page == widths.length - 1 ? 0 : dataOffset + pixels;
    u16(entries);
    entry(256, short, width); // ImageWidth
    entry(257, short, height); // ImageLength
    entry(258, short, 8); // BitsPerSample
    entry(259, short, 1); // Compression: none
    entry(262, short, 1); // PhotometricInterpretation: BlackIsZero
    entry(273, long, dataOffset); // StripOffsets
    if (orientation != null) entry(274, short, orientation); // Orientation
    entry(277, short, 1); // SamplesPerPixel
    entry(278, short, height); // RowsPerStrip
    entry(279, long, pixels); // StripByteCounts
    u32(next);
    out.add(List.filled(pixels, 0x80));
    offset = dataOffset + pixels;
  }
  return out.toBytes();
}

/// An animated GIF with [frames] frames of 4×3 pixels.
Uint8List _animatedGif(int frames) {
  final first = img.Image(width: 4, height: 3);
  for (var i = 1; i < frames; i++) {
    first.addFrame(img.Image(width: 4, height: 3));
  }
  return img.encodeGif(first);
}

bool _isPdf(Uint8List bytes) =>
    ascii.decode(bytes.sublist(0, 5), allowInvalid: true) == '%PDF-';

void main() {
  group('PrintablePdf.supports', () {
    test('PDFs and the image types the viewer shows', () {
      for (final type in [
        'application/pdf',
        'image/png',
        'image/jpeg',
        'image/gif',
        'image/webp',
        'image/tiff',
      ]) {
        expect(PrintablePdf.supports(type), isTrue, reason: type);
      }
    });

    test('nothing else', () {
      for (final type in [
        'application/octet-stream',
        'text/plain',
        'image/svg+xml',
        'application/vnd.oasis.opendocument.text',
      ]) {
        expect(PrintablePdf.supports(type), isFalse, reason: type);
      }
    });
  });

  group('imagePages', () {
    test('a single image is one page', () {
      final png = img.encodePng(img.Image(width: 5, height: 7));

      final pages = imagePages(png, mimeType: 'image/png');

      expect(pages, hasLength(1));
      expect(pages.single.width, 5);
      expect(pages.single.height, 7);
    });

    test('a multi-page TIFF gives one page per frame, none dropped', () {
      final tiff = _multiPageTiff([3, 4, 5]);

      final pages = imagePages(tiff, mimeType: 'image/tiff');

      expect(pages.map((p) => p.width), [3, 4, 5]);
    });

    test('an animated GIF gives its first frame only', () {
      final gif = _animatedGif(3);
      expect(img.decodeGif(gif)!.numFrames, 3);

      final pages = imagePages(gif, mimeType: 'image/gif');

      expect(pages, hasLength(1));
      expect(pages.single.width, 4);
    });

    test('a JPEG is one page', () {
      final jpeg = img.encodeJpg(img.Image(width: 6, height: 2));

      final pages = imagePages(jpeg, mimeType: 'image/jpeg');

      expect(pages, hasLength(1));
      expect(pages.single.width, 6);
    });

    test('a TIFF page turns as its Orientation tag says', () {
      // Orientation 6: stored 3 wide and 2 tall, shown rotated 90°.
      final tiff = _multiPageTiff([3, 3], orientation: 6);

      final pages = imagePages(tiff, mimeType: 'image/tiff').toList();

      expect(pages.map((p) => (p.width, p.height)), [(2, 3), (2, 3)]);
    });

    test('an image that cannot be decoded throws', () {
      expect(
        () => imagePages(
          Uint8List.fromList([1, 2, 3]),
          mimeType: 'image/png',
        ).toList(),
        throwsFormatException,
      );
    });
  });

  group('flattenOntoWhite', () {
    test(
      'prints transparent areas as white paper, opaque ones as they are',
      () {
        final image = img.Image(width: 3, height: 1, numChannels: 4)
          ..setPixelRgba(0, 0, 0, 0, 0, 0) // fully transparent black
          ..setPixelRgba(1, 0, 255, 0, 0, 128) // half transparent red
          ..setPixelRgba(2, 0, 10, 20, 30, 255); // opaque

        expect(flattenOntoWhite(image), [
          255, 255, 255, 255, //
          255, 127, 127, 255, //
          10, 20, 30, 255, //
        ]);
      },
    );

    test('keeps an image without alpha opaque', () {
      final image = img.Image(width: 1, height: 1)..setPixelRgb(0, 0, 1, 2, 3);

      expect(flattenOntoWhite(image), [1, 2, 3, 255]);
    });

    test('prints the transparent colour of a GIF as white', () {
      // A 1×1 GIF whose only pixel is its transparent colour; the image
      // encoder writes no transparency.
      final gif = img.decodeGif(
        base64Decode(
          'R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7',
        ),
      )!;

      expect(flattenOntoWhite(gif), [255, 255, 255, 255]);
    });
  });

  group('PrintablePdf.validate', () {
    test('accepts a PDF and readable images', () {
      PrintablePdf(
        bytes: Uint8List.fromList(ascii.encode('%PDF-1.7')),
        mimeType: 'application/pdf',
      ).validate();
      PrintablePdf(
        bytes: _multiPageTiff([3, 4]),
        mimeType: 'image/tiff',
      ).validate();
      PrintablePdf(
        bytes: img.encodeJpg(img.Image(width: 2, height: 2)),
        mimeType: 'image/jpeg',
      ).validate();
    });

    test('rejects an image whose header cannot be read', () {
      for (final type in ['image/png', 'image/jpeg', 'image/tiff']) {
        expect(
          () => PrintablePdf(
            bytes: Uint8List.fromList([1, 2, 3]),
            mimeType: type,
          ).validate(),
          throwsFormatException,
          reason: type,
        );
      }
    });
  });

  group('PrintablePdf.build', () {
    test('keeps only the PDF for the paper last asked for', () {
      final printable = PrintablePdf(
        bytes: img.encodePng(img.Image(width: 2, height: 2)),
        mimeType: 'image/png',
      );

      final a4 = printable.build(PdfPageFormat.a4);
      expect(printable.build(PdfPageFormat.a4), same(a4));
      final letter = printable.build(PdfPageFormat.letter);
      expect(letter, isNot(same(a4)));
      expect(printable.build(PdfPageFormat.a4), isNot(same(a4)));
    });

    test('hands a PDF over as it is', () async {
      final pdf = Uint8List.fromList(ascii.encode('%PDF-1.7 original'));

      final built = await PrintablePdf(
        bytes: pdf,
        mimeType: 'application/pdf',
      ).build(PdfPageFormat.a4);

      expect(built, same(pdf));
    });

    test('wraps an image in a PDF', () async {
      final png = img.encodePng(img.Image(width: 5, height: 7));

      final built = await PrintablePdf(
        bytes: png,
        mimeType: 'image/png',
      ).build(PdfPageFormat.letter);

      expect(_isPdf(built), isTrue);
    });

    test('builds a multi-page TIFF and an animated GIF', () async {
      for (final (bytes, type) in [
        (_multiPageTiff([3, 4]), 'image/tiff'),
        (_animatedGif(2), 'image/gif'),
      ]) {
        final built = await PrintablePdf(
          bytes: bytes,
          mimeType: type,
        ).build(PdfPageFormat.a4);
        expect(_isPdf(built), isTrue, reason: type);
      }
    });

    test('fails for an image that cannot be decoded', () {
      expect(
        PrintablePdf(
          bytes: Uint8List.fromList([1, 2, 3]),
          mimeType: 'image/tiff',
        ).build(PdfPageFormat.a4),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
