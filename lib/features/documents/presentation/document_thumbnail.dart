import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/connection/connection_value.dart';
import '../../../core/widgets/app_thumbnail.dart';
import 'document_list_controller.dart';

/// The thumbnail of Document [id], fetched through the repository; a
/// document icon while it loads or when there is none.
class DocumentThumbnail extends ConsumerWidget {
  const DocumentThumbnail(this.id, {super.key})
    : _variant = _DocumentThumbnailVariant.standard;

  /// The square size of a Material 3 list item's leading image, for short
  /// segmented lists such as the Overview's.
  const DocumentThumbnail.listImage(this.id, {super.key})
    : _variant = _DocumentThumbnailVariant.listImage;

  /// Full-bleed top preview inside a Document card.
  const DocumentThumbnail.cardMedia(this.id, {super.key})
    : _variant = _DocumentThumbnailVariant.cardMedia;

  final int id;
  final _DocumentThumbnailVariant _variant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytes = ref.watch(documentThumbnailProvider(id)).currentValue;
    return switch (_variant) {
      _DocumentThumbnailVariant.standard => AppThumbnail(bytes: bytes),
      _DocumentThumbnailVariant.listImage => AppThumbnail.listImage(
        bytes: bytes,
      ),
      _DocumentThumbnailVariant.cardMedia => AppThumbnail.cardMedia(
        bytes: bytes,
      ),
    };
  }
}

enum _DocumentThumbnailVariant { standard, listImage, cardMedia }
