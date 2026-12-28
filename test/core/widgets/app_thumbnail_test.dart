import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_thumbnail.dart';

/// A PNG of [width] × [height] pixels.
Future<Uint8List> _png(WidgetTester tester, int width, int height) async {
  final bytes = await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const Color(0xFF336699), BlendMode.src);
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    return data!.buffer.asUint8List();
  });
  return bytes!;
}

/// Shows [thumbnail] at a device pixel ratio of 2 and waits until its image
/// is decoded or has failed to.
Future<void> _pumpDecoded(WidgetTester tester, Widget thumbnail) async {
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(body: Center(child: thumbnail)),
    ),
  );
  final image = find.byType(Image);
  await tester.runAsync(
    () => precacheImage(
      tester.widget<Image>(image).image,
      tester.element(image),
      onError: (_, _) {},
    ),
  );
  await tester.pump();
}

Size _decodedSize(WidgetTester tester) {
  final image = tester.widget<RawImage>(find.byType(RawImage)).image!;
  return Size(image.width.toDouble(), image.height.toDouble());
}

void main() {
  testWidgets('without an image it is a document icon in onSurfaceVariant '
      'on surfaceContainerHigh, with no frame', (tester) async {
    final theme = AppTheme.light();
    final colors = theme.colorScheme;
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: const Scaffold(body: Center(child: AppThumbnail.listImage())),
      ),
    );

    expect(tester.getSize(find.byType(AppThumbnail)), const Size.square(56));
    final icon = tester.widget<Icon>(find.byIcon(Icons.description_outlined));
    expect(icon.color, colors.onSurfaceVariant);
    final fill = tester.widget<ColoredBox>(
      find.descendant(
        of: find.byType(AppThumbnail),
        matching: find.byType(ColoredBox),
      ),
    );
    expect(fill.color, colors.surfaceContainerHigh);
    final frames = tester
        .widgetList<Container>(
          find.descendant(
            of: find.byType(AppThumbnail),
            matching: find.byType(Container),
          ),
        )
        .where((c) => c.foregroundDecoration != null || c.decoration != null);
    expect(frames, isEmpty);
  });

  group('decodes at the displayed size in physical pixels, covering the box '
      'in the aspect ratio of the source:', () {
    // Box in physical pixels: 96 × 128, 112 × 112 and 400 × 300.
    final variants = <String, (Widget Function(Uint8List), Size, Size)>{
      'standard': (
        (bytes) => AppThumbnail(bytes: bytes),
        const Size(96, 135),
        const Size(180, 128),
      ),
      'listImage': (
        (bytes) => AppThumbnail.listImage(bytes: bytes),
        const Size(112, 157),
        const Size(157, 112),
      ),
      'cardMedia': (
        (bytes) => SizedBox(
          width: 200,
          height: 150,
          child: AppThumbnail.cardMedia(bytes: bytes),
        ),
        const Size(400, 560),
        const Size(420, 300),
      ),
    };
    for (final MapEntry(key: name, value: (build, portrait, landscape))
        in variants.entries) {
      testWidgets('$name, portrait source', (tester) async {
        final bytes = await _png(tester, 500, 700);
        await _pumpDecoded(tester, build(bytes));
        expect(_decodedSize(tester), portrait);
      });

      testWidgets('$name, landscape source', (tester) async {
        final bytes = await _png(tester, 700, 500);
        await _pumpDecoded(tester, build(bytes));
        expect(_decodedSize(tester), landscape);
      });

      testWidgets('$name, never upscaling a small source', (tester) async {
        final bytes = await _png(tester, 50, 70);
        await _pumpDecoded(tester, build(bytes));
        expect(_decodedSize(tester), const Size(50, 70));
      });
    }
  });

  testWidgets('a source smaller than the box on one side only keeps its size', (
    tester,
  ) async {
    final bytes = await _png(tester, 700, 60);
    await _pumpDecoded(tester, AppThumbnail.listImage(bytes: bytes));
    expect(_decodedSize(tester), const Size(700, 60));
  });

  testWidgets('covers the box, centred in a list and from the top in a card', (
    tester,
  ) async {
    final bytes = await _png(tester, 500, 700);

    await _pumpDecoded(tester, AppThumbnail.listImage(bytes: bytes));
    var image = tester.widget<RawImage>(find.byType(RawImage));
    expect(image.fit, BoxFit.cover);
    expect(image.alignment, Alignment.center);
    expect(tester.getSize(find.byType(RawImage)), const Size.square(56));

    await _pumpDecoded(
      tester,
      SizedBox(
        width: 200,
        height: 150,
        child: AppThumbnail.cardMedia(bytes: bytes),
      ),
    );
    image = tester.widget<RawImage>(find.byType(RawImage));
    expect(image.fit, BoxFit.cover);
    expect(image.alignment, Alignment.topCenter);
    expect(tester.getSize(find.byType(RawImage)), const Size(200, 150));
  });

  testWidgets('shows the document icon for bytes that are no image', (
    tester,
  ) async {
    await _pumpDecoded(
      tester,
      AppThumbnail.listImage(bytes: Uint8List.fromList([1, 2, 3])),
    );
    expect(find.byIcon(Icons.description_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
