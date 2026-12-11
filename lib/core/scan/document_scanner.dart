import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_doc_scanner/flutter_doc_scanner.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Captures paper with the camera (device seam). The system scanner finds
/// the edges of each page, corrects its perspective and returns a PDF.
abstract interface class DocumentScanner {
  /// Whether the scanner can run on this device at all: false where there
  /// is no camera it can use, such as on an iOS simulator.
  Future<bool> isAvailable();

  /// Opens the scanner and returns the scanned document as a PDF, or `null`
  /// when the user cancelled.
  ///
  /// Throws [ScannerUnavailable] when [isAvailable] is false,
  /// [CameraAccessDenied] when the app may not use the camera and
  /// [DocumentScanException] when the scanner fails for any other reason.
  Future<Uint8List?> scan();
}

/// The app may not use the camera.
class CameraAccessDenied implements Exception {
  const CameraAccessDenied();
}

/// The device has no camera the scanner can use.
class ScannerUnavailable implements Exception {
  const ScannerUnavailable();
}

/// The scanner failed. [diagnostics] is a formatted, loggable description.
class DocumentScanException implements Exception {
  const DocumentScanException(this.diagnostics);

  final String diagnostics;

  @override
  String toString() => 'DocumentScanException: $diagnostics';
}

/// [DocumentScanner] with the system document scanner: ML Kit on Android,
/// VisionKit on iOS.
///
/// Only iOS reports a denied camera as [CameraAccessDenied]. On Android the
/// scanner in Google Play services asks for the camera itself and never
/// reports a denial to the app.
///
/// On iOS, VisionKit ends the app when its document camera is opened where
/// it cannot run, so [scan] asks [isAvailable] first, through the
/// `paperless_ai/camera` channel in ios/Runner/AppDelegate.swift. On
/// Android the scanner reports a missing camera as an error itself.
class DeviceDocumentScanner implements DocumentScanner {
  const DeviceDocumentScanner();

  /// Maximum pages per scan session (ML Kit defaults to 4).
  static const _maxPages = 100;

  static const _channel = MethodChannel('paperless_ai/camera');

  @override
  Future<bool> isAvailable() async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return true;
    return await _channel.invokeMethod<bool>('scannerAvailable') ?? false;
  }

  @override
  Future<Uint8List?> scan() async {
    if (!await isAvailable()) throw const ScannerUnavailable();
    final PdfScanResult? result;
    try {
      result = await FlutterDocScanner().getScannedDocumentAsPdf(
        page: _maxPages,
      );
    } on DocScanException catch (e) {
      if (e.code == DocScanException.codeCancelled) return null;
      if (e.code.toLowerCase() == 'permission_denied') {
        throw const CameraAccessDenied();
      }
      final buffer = StringBuffer('${e.code}: ${e.message}');
      if (e.details != null) buffer.write('\ndetails: ${e.details}');
      throw DocumentScanException(buffer.toString());
    }
    if (result == null) return null;

    final file = _fileFromUriOrPath(result.pdfUri);
    try {
      return await file.readAsBytes();
    } finally {
      // The PDF is held in memory now; remove the temporary file on disk.
      try {
        if (await file.exists()) await file.delete();
      } on FileSystemException {
        // Best-effort cleanup.
      }
    }
  }
}

/// Resolves both `file://` URIs (Android ML Kit) and plain file paths (iOS).
File _fileFromUriOrPath(String uriOrPath) {
  final uri = Uri.tryParse(uriOrPath);
  if (uri != null && uri.scheme == 'file') return File.fromUri(uri);
  return File(uriOrPath);
}

/// The app's [DocumentScanner]. Override in tests with a fake.
final documentScannerProvider = Provider<DocumentScanner>(
  (ref) => const DeviceDocumentScanner(),
);
