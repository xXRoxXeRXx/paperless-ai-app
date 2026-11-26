import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Combines scanned [pages] (JPEG or PNG images, in order) into one PDF on
/// the device, one page per image.
///
/// Each page is as wide as A4 and as tall as its image's aspect ratio
/// needs, so nothing is cropped or padded. JPEG pages are embedded as they
/// are, without re-encoding.
Future<Uint8List> scanPdf(List<Uint8List> pages) {
  final doc = pw.Document();
  for (final bytes in pages) {
    final image = pw.MemoryImage(bytes);
    final width = PdfPageFormat.a4.width;
    final height = width * image.height! / image.width!;
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(width, height),
        margin: pw.EdgeInsets.zero,
        build: (context) => pw.Image(image, fit: pw.BoxFit.fill),
      ),
    );
  }
  return doc.save();
}
