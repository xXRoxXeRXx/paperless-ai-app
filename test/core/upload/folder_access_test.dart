import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/upload/folder_access.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('paperless_ai/folder_access');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const folders = DeviceFolderAccess();
  const entry = FolderEntry(
    uri: 'content://tree/Scans/document/Letter.pdf',
    path: 'Letter.pdf',
    size: 3,
    lastModified: 0,
  );

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  void failWith(String code) => messenger.setMockMethodCallHandler(
    channel,
    (call) async => throw PlatformException(
      code: code,
      message: 'java.lang.OutOfMemoryError: no room',
    ),
  );

  test('a folder the device cannot read is not reachable', () async {
    failWith('FOLDER_ACCESS');

    await expectLater(
      folders.list('content://tree/Scans'),
      throwsA(isA<FolderNotReachable>()),
    );
    await expectLater(
      folders.openRead(entry).toList(),
      throwsA(isA<FolderNotReachable>()),
    );
  });

  test('any other failure on the device side keeps its cause', () async {
    failWith('FOLDER_ACCESS_FAILED');

    await expectLater(
      folders.list('content://tree/Scans'),
      throwsA(
        isA<PlatformException>().having(
          (e) => e.message,
          'message',
          contains('OutOfMemoryError'),
        ),
      ),
    );
    await expectLater(
      folders.openRead(entry).toList(),
      throwsA(isA<PlatformException>()),
    );
  });

  test('a failure while reading a file keeps its cause too', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      return switch (call.method) {
        'open' => 1,
        'close' => null,
        _ => throw PlatformException(code: 'FOLDER_ACCESS_FAILED'),
      };
    });

    await expectLater(
      folders.openRead(entry).toList(),
      throwsA(isA<PlatformException>()),
    );
  });
}
