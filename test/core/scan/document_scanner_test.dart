import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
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
  TestWidgetsFlutterBinding.ensureInitialized();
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

  group('without a camera the scanner can use', () {
    const channel = MethodChannel('paperless_ai/camera');
    late List<String> calls;

    void answer(bool available) {
      calls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call.method);
            return available;
          });
    }

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test(
      'on iOS the scanner is never opened and says it is unavailable',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        answer(false);
        final platform = _FakeDocScannerPlatform((page) async => null);
        FlutterDocScannerPlatform.instance = platform;

        expect(await const DeviceDocumentScanner().isAvailable(), isFalse);
        await expectLater(
          const DeviceDocumentScanner().scan(),
          throwsA(isA<ScannerUnavailable>()),
        );
        expect(platform.lastPage, isNull);
        expect(calls, ['scannerAvailable', 'scannerAvailable']);
      },
    );

    test('on iOS with a camera the scanner opens', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      answer(true);
      final platform = _FakeDocScannerPlatform((page) async => null);
      FlutterDocScannerPlatform.instance = platform;

      expect(await const DeviceDocumentScanner().scan(), isNull);
      expect(platform.lastPage, 100);
    });

    test('on Android the app does not ask: the scanner reports it', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      answer(false);

      expect(await const DeviceDocumentScanner().isAvailable(), isTrue);
      expect(calls, isEmpty);
    });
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
