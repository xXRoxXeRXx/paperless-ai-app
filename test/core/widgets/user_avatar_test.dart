import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/user_avatar.dart';

import '../../support/test_png.dart';

/// Shows [avatar] at a device pixel ratio of 2.
Future<void> _pump(WidgetTester tester, Widget avatar) async {
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(body: Center(child: avatar)),
    ),
  );
}

/// The size the picture of the shown avatar is decoded at.
Future<Size> _decodedSize(WidgetTester tester) async {
  final avatar = find.byType(CircleAvatar);
  final provider = tester.widget<CircleAvatar>(avatar).backgroundImage!;
  await tester.runAsync(() => precacheImage(provider, tester.element(avatar)));
  await tester.pump();
  late Size size;
  final listener = ImageStreamListener((info, _) {
    size = Size(info.image.width.toDouble(), info.image.height.toDouble());
    info.dispose();
  });
  // Already decoded, so the listener is called at once.
  provider.resolve(createLocalImageConfiguration(tester.element(avatar)))
    ..addListener(listener)
    ..removeListener(listener);
  return size;
}

void main() {
  // An avatar of 40 dp covers 80 × 80 physical pixels.
  final cases = <String, (Size, Size)>{
    'a square source': (const Size(500, 500), const Size(80, 80)),
    'a portrait source': (const Size(500, 700), const Size(80, 112)),
    'a landscape source': (const Size(700, 500), const Size(112, 80)),
    'a small source, not upscaled': (const Size(50, 70), const Size(50, 70)),
  };
  for (final MapEntry(key: name, value: (source, decoded)) in cases.entries) {
    testWidgets('decodes at the displayed size, covering the circle: $name', (
      tester,
    ) async {
      final bytes = await testPng(
        tester,
        source.width.toInt(),
        source.height.toInt(),
      );
      await _pump(
        tester,
        AccountAvatarCircle(name: 'Anna Schmidt', bytes: bytes, size: 40),
      );
      expect(await _decodedSize(tester), decoded);
      expect(tester.getSize(find.byType(CircleAvatar)), const Size.square(40));
      expect(find.text('AS'), findsNothing);
    });
  }

  testWidgets('without a picture it shows the initials', (tester) async {
    await _pump(tester, const AccountAvatarCircle(name: 'Anna Schmidt'));
    expect(find.text('AS'), findsOneWidget);
    expect(find.byIcon(Icons.person_outline), findsNothing);
  });

  testWidgets('without a picture and a name it shows the person icon', (
    tester,
  ) async {
    await _pump(tester, const AccountAvatarCircle(name: null));
    expect(find.byIcon(Icons.person_outline), findsOneWidget);
  });
}
