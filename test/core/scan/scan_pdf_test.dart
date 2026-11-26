import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/scan/scan_pdf.dart';

import '../../support/fake_document_scanner.dart';

void main() {
  test('scanned pages become one PDF with one page each, in order', () async {
    final pdf = await scanPdf([fakePage(2), fakePage(0), fakePage(1)]);

    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    expect(pageCountOf(pdf), 3);
    expect(fakePagesIn(pdf), [2, 0, 1]);
  });
}
