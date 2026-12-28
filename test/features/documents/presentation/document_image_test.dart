import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/documents/presentation/document_image.dart';

void main() {
  testWidgets('frees the image when it is replaced or closed', (tester) async {
    final cache = PaintingBinding.instance.imageCache;
    Future<ImageProvider> show(Uint8List bytes) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: DocumentImageView(bytes: bytes),
        ),
      );
      final image = tester.widget<Image>(find.byType(Image)).image;
      await tester.runAsync(
        () => precacheImage(image, tester.element(find.byType(Image))),
      );
      await tester.pump();
      return image;
    }

    final first = await show(_blankPng(100, 100));
    expect(cache.containsKey(first), isTrue);

    final second = await show(_blankPng(200, 200));
    expect(cache.containsKey(first), isFalse);
    expect(cache.containsKey(second), isTrue);

    await tester.pumpWidget(const SizedBox());
    expect(cache.containsKey(second), isFalse);
    expect(cache.currentSizeBytes, 0);
  });
}

/// A blank PNG with 1 bit per pixel.
Uint8List _blankPng(int width, int height) {
  Uint8List uint32(int value) =>
      Uint8List(4)..buffer.asByteData().setUint32(0, value);

  List<int> chunk(String type, List<int> data) {
    final body = [...type.codeUnits, ...data];
    return [...uint32(data.length), ...body, ...uint32(_crc32(body))];
  }

  return Uint8List.fromList([
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
    ...chunk('IHDR', [...uint32(width), ...uint32(height), 1, 0, 0, 0, 0]),
    ...chunk('IDAT', zlib.encode(Uint8List(((width + 7) ~/ 8 + 1) * height))),
    ...chunk('IEND', const []),
  ]);
}

int _crc32(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc ^= byte;
    for (var i = 0; i < 8; i++) {
      crc = crc.isOdd ? (crc >> 1) ^ 0xEDB88320 : crc >> 1;
    }
  }
  return crc ^ 0xFFFFFFFF;
}
