import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/app_thumbnail.dart';
import 'document_list_controller.dart';

/// The thumbnail of Document [id], fetched through the repository; a
/// document icon while it loads or when there is none.
class DocumentThumbnail extends ConsumerWidget {
  const DocumentThumbnail(this.id, {super.key}) : listImage = false;

  /// The square size of a Material 3 list item's leading image, for short
  /// segmented lists such as the Overview's.
  const DocumentThumbnail.listImage(this.id, {super.key}) : listImage = true;

  final int id;
  final bool listImage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytes = ref.watch(documentThumbnailProvider(id)).value;
    return listImage
        ? AppThumbnail.listImage(bytes: bytes)
        : AppThumbnail(bytes: bytes);
  }
}
