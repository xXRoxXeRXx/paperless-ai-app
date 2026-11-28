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
  const AppThumbnail({super.key, this.bytes, this.width = 48, this.height = 64})
    : _clip = true,
      _alignment = Alignment.center;

  /// A larger preview, where the image itself matters, such as a scanned
  /// page under review.
  const AppThumbnail.large({super.key, this.bytes})
    : width = 72,
      height = 96,
      _clip = true,
      _alignment = Alignment.center;

  /// The square leading image of a Material 3 list item.
  const AppThumbnail.listImage({super.key, this.bytes})
    : width = AppListTokens.leadingImage,
      height = AppListTokens.leadingImage,
      _clip = true,
      _alignment = Alignment.center;

  /// Full-bleed top preview inside a card: fills its parent bounds and
  /// aligns the image to the top so the letterhead stays visible; the card
  /// clips the corners.
  const AppThumbnail.cardMedia({super.key, this.bytes})
    : width = null,
      height = null,
      _clip = false,
      _alignment = Alignment.topCenter;

  final Uint8List? bytes;
  final double? width;
  final double? height;
  final bool _clip;
  final AlignmentGeometry _alignment;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final placeholder = ColoredBox(
      color: colors.surfaceContainerHigh,
      child: Center(
        child: Icon(Icons.description_outlined, color: colors.onSurfaceVariant),
      ),
    );
    final content = bytes == null
        ? placeholder
        : Image.memory(
            bytes!,
            fit: BoxFit.cover,
            alignment: _alignment,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => placeholder,
          );
    final sized = width == null && height == null
        ? content
        : SizedBox(width: width, height: height, child: content);
    if (!_clip) return sized;
    return ClipRRect(
      borderRadius: const BorderRadius.all(
        Radius.circular(AppListTokens.leadingImageRadius),
      ),
      child: sized,
    );
  }
}
