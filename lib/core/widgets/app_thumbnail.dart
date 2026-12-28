import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// A small Document preview from image [bytes], with rounded corners and
/// no frame. Shows a document icon on `surfaceContainerHigh` while [bytes]
/// is null (loading or no thumbnail) or cannot be decoded.
///
/// The image is decoded at the size it is shown at, not at its full
/// resolution, as lists hold many of them at once.
///
/// It only displays bytes: fetching them is the caller's job, so no image
/// URL (and no API Key) ever reaches the image pipeline.
class AppThumbnail extends StatelessWidget {
  const AppThumbnail({super.key, this.bytes, this.width = 48, this.height = 64})
    : _clip = true,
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
    final bytes = this.bytes;
    final content = bytes == null
        ? placeholder
        : LayoutBuilder(
            builder: (context, constraints) => Image(
              image: _imageFor(
                bytes,
                constraints.biggest * MediaQuery.devicePixelRatioOf(context),
              ),
              fit: BoxFit.cover,
              alignment: _alignment,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => placeholder,
            ),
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

  /// [bytes] decoded to cover [box] (in physical pixels), or at full
  /// resolution when the box has no size to decode for.
  static ImageProvider _imageFor(Uint8List bytes, Size box) {
    final image = MemoryImage(bytes);
    if (!box.isFinite || box.isEmpty) return image;
    return _CoverImage(
      image,
      width: box.width.ceil(),
      height: box.height.ceil(),
    );
  }
}

/// Decodes [image] at the smallest size that still covers [width] × [height]
/// pixels in its own aspect ratio, and never larger than its source.
///
/// [ResizeImage] cannot do this: its policies either distort the image or fit
/// it inside the box, and which side to give it depends on the source.
@immutable
class _CoverImage extends ImageProvider<_CoverImage> {
  const _CoverImage(this.image, {required this.width, required this.height});

  final MemoryImage image;
  final int width;
  final int height;

  @override
  Future<_CoverImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    _CoverImage key,
    ImageDecoderCallback decode,
  ) => key.image.loadImage(
    key.image,
    (buffer, {getTargetSize}) => decode(buffer, getTargetSize: key._targetSize),
  );

  ui.TargetImageSize _targetSize(int sourceWidth, int sourceHeight) {
    if (sourceWidth <= width || sourceHeight <= height) {
      return ui.TargetImageSize(width: sourceWidth, height: sourceHeight);
    }
    // The side that needs the larger scale gets the size of the box, the
    // other one follows, rounded up.
    if (width * sourceHeight >= height * sourceWidth) {
      return ui.TargetImageSize(
        width: width,
        height: (sourceHeight * width / sourceWidth).ceil(),
      );
    }
    return ui.TargetImageSize(
      width: (sourceWidth * height / sourceHeight).ceil(),
      height: height,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _CoverImage &&
      other.image == image &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(image, width, height);
}
