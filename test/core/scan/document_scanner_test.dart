import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_doc_scanner/flutter_doc_scanner.dart';
import 'package:flutter_doc_scanner/flutter_doc_scanner_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/scan/document_scanner.dart';

class _FakeDocScannerPlatform extends FlutterDocScannerPlatform {
  _FakeDocScannerPlatform(this._handler);

  final Future<dynamic> Function(int page) _handler;
  int? lastPage;

  @override
  Future<dynamic> getScannedDocumentAsPdf(int page) {
    lastPage = page;
    return _handler(page);
  }
}

void main() {
  late FlutterDocScannerPlatform originalPlatform;
  late Directory tempDir;

  setUp(() async {
    originalPlatform = FlutterDocScannerPlatform.instance;
    tempDir = await Directory.systemTemp.createTemp('device_scanner_test_');
  });

  tearDown(() async {
    FlutterDocScannerPlatform.instance = originalPlatform;
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  test(
    'reads a file:// URI (Android) and deletes the temporary file',
    () async {
      final pdfFile = File('${tempDir.path}/android_scan.pdf');
      final expected = Uint8List.fromList([0x25, 0x50, 0x44, 0x46]);
      await pdfFile.writeAsBytes(expected);

      final platform = _FakeDocScannerPlatform(
        (page) async => {'pdfUri': pdfFile.uri.toString(), 'pageCount': 2},
      );
      FlutterDocScannerPlatform.instance = platform;

      final result = await const DeviceDocumentScanner().scan();

      expect(platform.lastPage, 100);
      expect(result, expected);
      expect(await pdfFile.exists(), isFalse);
    },
  );

  test(
    'reads a plain file path (iOS) and deletes the temporary file',
    () async {
      final pdfFile = File('${tempDir.path}/ios_scan.pdf');
      final expected = Uint8List.fromList([1, 2, 3, 4]);
      await pdfFile.writeAsBytes(expected);

      FlutterDocScannerPlatform.instance = _FakeDocScannerPlatform(
        (page) async => pdfFile.path,
      );

      final result = await const DeviceDocumentScanner().scan();

      expect(result, expected);
      expect(await pdfFile.exists(), isFalse);
    },
  );

  test('returns null when the user cancels', () async {
    FlutterDocScannerPlatform.instance = _FakeDocScannerPlatform(
      (page) async => null,
    );

    expect(await const DeviceDocumentScanner().scan(), isNull);
  });

  test('returns null on DocScanException.codeCancelled', () async {
    FlutterDocScannerPlatform.instance = _FakeDocScannerPlatform(
      (page) async => throw const DocScanException(
        code: DocScanException.codeCancelled,
        message: 'Cancelled',
      ),
    );

    expect(await const DeviceDocumentScanner().scan(), isNull);
  });

  test('maps permission_denied to CameraAccessDenied', () async {
    FlutterDocScannerPlatform.instance = _FakeDocScannerPlatform(
      (page) async => throw const DocScanException(
        code: 'PERMISSION_DENIED',
        message: 'Denied',
      ),
    );

    expect(
      () => const DeviceDocumentScanner().scan(),
      throwsA(isA<CameraAccessDenied>()),
    );
  });

  test('translates other DocScanException errors', () async {
    FlutterDocScannerPlatform.instance = _FakeDocScannerPlatform(
      (page) async => throw const DocScanException(
        code: DocScanException.codeScanFailed,
        message: 'Boom',
        details: 'GMS missing',
      ),
    );

    expect(
      () => const DeviceDocumentScanner().scan(),
      throwsA(
        isA<DocumentScanException>().having(
          (e) => e.diagnostics,
          'diagnostics',
          allOf(
            contains('SCAN_FAILED'),
            contains('Boom'),
            contains('GMS missing'),
          ),
        ),
      ),
    );
  });
}
