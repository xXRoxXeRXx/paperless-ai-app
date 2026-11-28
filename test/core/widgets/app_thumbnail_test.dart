import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_thumbnail.dart';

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
}
