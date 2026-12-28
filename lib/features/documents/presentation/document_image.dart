import 'dart:typed_data';

import 'package:flutter/widgets.dart';

/// Shows the image in [bytes] and frees its memory when it is closed.
class DocumentImageView extends StatefulWidget {
  const DocumentImageView({super.key, required this.bytes, this.errorBuilder});

  final Uint8List bytes;
  final ImageErrorWidgetBuilder? errorBuilder;

  @override
  State<DocumentImageView> createState() => _DocumentImageViewState();
}

class _DocumentImageViewState extends State<DocumentImageView> {
  late MemoryImage _image = MemoryImage(widget.bytes);

  @override
  void didUpdateWidget(DocumentImageView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.bytes, widget.bytes)) {
      _evict();
      _image = MemoryImage(widget.bytes);
    }
  }

  @override
  void dispose() {
    _evict();
    super.dispose();
  }

  /// A full-resolution image takes up much of the image cache. Left there, it
  /// would stay in memory after closing and push out the thumbnails.
  void _evict() => PaintingBinding.instance.imageCache.evict(_image);

  @override
  Widget build(BuildContext context) => Image(
    image: _image,
    fit: BoxFit.contain,
    gaplessPlayback: true,
    errorBuilder: widget.errorBuilder,
  );
}
