import 'dart:io';
import 'dart:typed_data';

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Captures paper with the camera (device seam). The system scanner finds
/// the edges of each page and corrects its perspective.
abstract interface class DocumentScanner {
  /// Opens the scanner and returns the captured pages as images, in order.
  /// Empty when the user cancelled. With [singlePage] the scanner stops
  /// after one page, for a retake.
  ///
  /// Throws [CameraAccessDenied] when the app may not use the camera.
  Future<List<Uint8List>> scan({bool singlePage = false});
}

/// The app may not use the camera.
class CameraAccessDenied implements Exception {
  const CameraAccessDenied();
}

/// [DocumentScanner] with the system document scanner: ML Kit on Android,
/// VisionKit on iOS.
///
/// Only iOS reports a denied camera as [CameraAccessDenied]. On Android the
/// scanner in Google Play services asks for the camera itself and never
/// reports a denial to the app.
class DeviceDocumentScanner implements DocumentScanner {
  const DeviceDocumentScanner();

  @override
  Future<List<Uint8List>> scan({bool singlePage = false}) async {
    final ScanResult? result;
    try {
      result = await CunningDocumentScanner.scanDocuments(
        noOfPages: singlePage ? 1 : 100,
        // JPEG goes into the PDF without re-encoding.
        iosScannerOptions: IosScannerOptions(
          imageFormat: IosImageFormat.jpg,
          jpgCompressionQuality: 0.7,
        ),
      );
    } on CunningDocumentScannerException catch (e) {
      if (e.code == 'permission_denied') throw const CameraAccessDenied();
      rethrow;
    }
    if (result == null) return const [];
    try {
      return [for (final path in result.images) await File(path).readAsBytes()];
    } finally {
      // The pages are held in memory now; nothing stays on disk.
      await CunningDocumentScanner.cleanCache();
    }
  }
}

/// The app's [DocumentScanner]. Override in tests with a fake.
final documentScannerProvider = Provider<DocumentScanner>(
  (ref) => const DeviceDocumentScanner(),
);
