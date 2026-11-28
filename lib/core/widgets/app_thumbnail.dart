import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// A small Document preview from image [bytes], with rounded corners and
/// no frame. Shows a document icon on `surfaceContainerHigh` while [bytes]
/// is null (loading or no thumbnail) or cannot be decoded.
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
    final colors = Theme.of(context).colorScheme;
    final placeholder = ColoredBox(
      color: colors.surfaceContainerHigh,
      child: Center(
        child: Icon(Icons.description_outlined, color: colors.onSurfaceVariant),
      ),
    );
    return ClipRRect(
      borderRadius: const BorderRadius.all(
        Radius.circular(AppShapeTokens.small),
      ),
      child: SizedBox(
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
