import 'dart:convert';
import 'dart:typed_data';

import 'package:paperless_ai/core/scan/camera_permission.dart';
import 'package:paperless_ai/core/scan/document_scanner.dart';

/// Captures a PDF as if the user scanned it with the camera (device seam).
class FakeDocumentScanner implements DocumentScanner {
  /// Each [scan] hands out the next entry of [results]:
  /// - [Uint8List]: the scanned PDF bytes.
  /// - `null`: the user cancelled.
  /// - [Object] (an exception): thrown by [scan].
  ///
  /// Once [results] run out, a scan is cancelled (`null`).
  FakeDocumentScanner([List<Object?>? results])
    : results = results ?? [fakeScannedPdf];

  final List<Object?> results;

  /// False stands for a device without a camera the scanner can use.
  bool available = true;

  /// How many times [scan] was called.
  int scans = 0;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<Uint8List?> scan() async {
    if (!available) throw const ScannerUnavailable();
    scans++;
    if (results.isEmpty) return null;
    final next = results.removeAt(0);
    if (next == null) return null;
    if (next is Uint8List) return next;
    throw next;
  }
}

/// Answers for the camera permission as the system would (device seam).
class FakeCameraPermission implements CameraPermission {
  FakeCameraPermission([this.access = CameraAccess.granted, this.answer]);

  /// The current state.
  CameraAccess access;

  /// What the user answers when asked; null leaves [access] as it is.
  CameraAccess? answer;

  int requests = 0;
  int settingsOpened = 0;

  @override
  Future<CameraAccess> status() async => access;

  @override
  Future<CameraAccess> request() async {
    requests++;
    if (answer case final answer?) access = answer;
    return access;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;
}

/// Minimal synthetic PDF bytes returned by [FakeDocumentScanner] by default.
final Uint8List fakeScannedPdf = Uint8List.fromList(
  utf8.encode('%PDF-1.4\n%fake-scan\n%%EOF\n'),
);
