import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// [bytes] decoded to cover [box] (in physical pixels), or at full
/// resolution when the box has no size to decode for.
ImageProvider coverMemoryImage(Uint8List bytes, Size box) {
  final image = MemoryImage(bytes);
  if (!box.isFinite || box.isEmpty) return image;
  return CoverImage(image, width: box.width.ceil(), height: box.height.ceil());
}

/// Decodes [image] at the smallest size that still covers [width] × [height]
/// pixels in its own aspect ratio, and never larger than its source.
///
/// [ResizeImage] cannot do this: its policies either distort the image or fit
/// it inside the box, and which side to give it depends on the source.
@immutable
class CoverImage extends ImageProvider<CoverImage> {
  const CoverImage(this.image, {required this.width, required this.height});

  final MemoryImage image;
  final int width;
  final int height;

  @override
  Future<CoverImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(CoverImage key, ImageDecoderCallback decode) =>
      key.image.loadImage(
        key.image,
        (buffer, {getTargetSize}) =>
            decode(buffer, getTargetSize: key._targetSize),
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
      other is CoverImage &&
      other.image == image &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(image, width, height);
}
