import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/capabilities/capabilities.dart';
import '../../../../core/connection/connection_controller.dart';
import '../../../../core/upload/upload_library_store.dart';
import '../../../../core/widgets/app_list_group.dart';
import '../../../upload/presentation/upload_library_choice.dart';

/// Uploads: the upload Library, where every upload from this device goes.
/// Shown only while connected to a Built-in Archive with at least two
/// Libraries the user may upload to, or while a chosen Library is no
/// longer available (see [offersUploadLibrary]).
class UploadSettings extends ConsumerWidget {
  const UploadSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connected =
        ref.watch(connectionControllerProvider).value is Connected;
    final caps = ref.watch(capabilitiesProvider).current;
    final chosen = ref.watch(uploadLibraryProvider).value;
    if (!connected || !offersUploadLibrary(caps, chosen)) {
      return const SizedBox.shrink();
    }
    return const AppListGroup(children: [UploadLibraryChoiceItem()]);
  }
}
