import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/app_thumbnail.dart';
import 'document_list_controller.dart';

/// The thumbnail of Document [id], fetched through the repository; a
/// document icon while it loads or when there is none.
class DocumentThumbnail extends ConsumerWidget {
  const DocumentThumbnail(this.id, {super.key});

  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      AppThumbnail(bytes: ref.watch(documentThumbnailProvider(id)).value);
}
