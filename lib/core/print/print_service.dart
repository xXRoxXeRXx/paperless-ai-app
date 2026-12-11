import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

/// Builds the PDF to print for the paper [format] the user picked.
typedef PrintLayout = Future<Uint8List> Function(PdfPageFormat format);

/// Sends PDFs to the system print dialog (device seam): AirPrint on iOS,
/// the Print Framework on Android.
abstract interface class PrintService {
  /// Opens the print dialog for the PDF [layout] builds, as a print job
  /// named [name]. True when it was printed, false when the user
  /// cancelled; throws when printing failed.
  Future<bool> printPdf({required String name, required PrintLayout layout});
}

/// [PrintService] with the platform print dialog.
class DevicePrintService implements PrintService {
  const DevicePrintService();

  @override
  Future<bool> printPdf({required String name, required PrintLayout layout}) =>
      Printing.layoutPdf(name: name, onLayout: layout);
}

/// The app's [PrintService]. Override in tests with a fake.
final printServiceProvider = Provider<PrintService>(
  (ref) => const DevicePrintService(),
);
