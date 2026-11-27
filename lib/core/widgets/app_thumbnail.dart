import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// A small Document preview from image [bytes], framed by a hairline. Shows a document icon
/// while [bytes] is null (loading or no thumbnail) or cannot be decoded.
///
/// It only displays bytes: fetching them is the caller's job, so no image
/// URL (and no API Key) ever reaches the image pipeline.
class AppThumbnail extends StatelessWidget {
  const AppThumbnail({
    super.key,
    this.bytes,
    this.width = 48,
    this.height = 64,
  });

  /// A larger preview, where the image itself matters, such as a scanned
  /// page under review.
  const AppThumbnail.large({super.key, this.bytes}) : width = 72, height = 96;

  /// The square leading image of a Material 3 list item.
  const AppThumbnail.listImage({super.key, this.bytes})
    : width = 56,
      height = 56;

  final Uint8List? bytes;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final ink = context.ink;
    final placeholder = ColoredBox(
      color: ink.surface2,
      child: Center(child: Icon(Icons.description_outlined, color: ink.faint)),
    );
    const radius = BorderRadius.all(Radius.circular(AppShapeTokens.small));
    final frame = ShapeDecoration(
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: ink.border, width: AppSizeTokens.hairline),
      ),
    );
    return ClipRRect(
      borderRadius: radius,
      child: Container(
        foregroundDecoration: frame,
        width: width,
        height: height,
        child: bytes == null
            ? placeholder
            : Image.memory(
                bytes!,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}
