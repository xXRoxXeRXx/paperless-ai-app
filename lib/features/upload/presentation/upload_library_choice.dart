import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/upload/upload_library_store.dart';
import '../../../core/widgets/app_choice_list_item.dart';
import '../../../core/widgets/app_menu_button.dart';
import '../../../core/widgets/app_tonal_icon.dart';
import '../../../l10n/generated/app_localizations.dart';

/// The choice that leaves the Library to the Instance. Library ids are
/// positive, so it never names one.
const _instanceDefault = 0;

/// Whether Settings offers the upload Library: when
/// [Capabilities.canChooseUploadLibrary], and also while a [chosen]
/// Library is kept that may no longer be available, so the user can pick
/// another. Never in Companion Mode or on Paperless-ngx, which have no
/// Libraries.
bool offersUploadLibrary(Capabilities? caps, UploadLibrary? chosen) {
  if (caps == null) return false;
  if (caps.canChooseUploadLibrary) return true;
  return chosen != null && caps.hasLibraries && caps.upload.isAvailable;
}

/// How the upload Library [chosen] reads: its current name, "Instance
/// default", or its kept name marked no longer available once it is
/// missing from [caps]' upload Libraries.
String uploadLibraryLabel(
  AppLocalizations l10n,
  Capabilities caps,
  UploadLibrary? chosen,
) {
  if (chosen == null) return l10n.uploadLibraryInstanceDefault;
  final current = caps.uploadLibraries
      .where((l) => l.id == chosen.id)
      .firstOrNull;
  return current?.name ?? l10n.uploadLibraryUnavailable(chosen.name);
}

/// The choices of the upload Library: "Instance default", every Library
/// the user may upload to, and a [chosen] one no longer among them.
List<AppMenuOption<int>> _options(
  AppLocalizations l10n,
  Capabilities caps,
  UploadLibrary? chosen,
) => [
  AppMenuOption(
    value: _instanceDefault,
    label: l10n.uploadLibraryInstanceDefault,
  ),
  for (final library in caps.uploadLibraries)
    AppMenuOption(value: library.id, label: library.name),
  if (chosen != null && !caps.uploadLibraries.any((l) => l.id == chosen.id))
    AppMenuOption(
      value: chosen.id,
      label: l10n.uploadLibraryUnavailable(chosen.name),
    ),
];

/// Keeps the choice [id] as the upload Library. A Library that is no
/// longer available cannot be chosen again: it stays as it is.
void _select(WidgetRef ref, Capabilities caps, int id) {
  final controller = ref.read(uploadLibraryProvider.notifier);
  if (id == _instanceDefault) {
    unawaited(controller.select(null));
    return;
  }
  final library = caps.uploadLibraries.where((l) => l.id == id).firstOrNull;
  if (library == null) return;
  unawaited(
    controller.select(UploadLibrary(id: library.id, name: library.name)),
  );
}

/// Settings: the upload Library, where every upload from this device goes.
/// Shown only where [offersUploadLibrary].
class UploadLibraryChoiceItem extends ConsumerWidget {
  const UploadLibraryChoiceItem({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final caps = ref.watch(capabilitiesProvider).current;
    final chosen = ref.watch(uploadLibraryProvider);
    if (caps == null || !offersUploadLibrary(caps, chosen.value)) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    final options = _options(l10n, caps, chosen.value);
    final labels = {for (final o in options) o.value: o.label};
    return AppChoiceListItem<int>(
      leadingIcon: Icons.folder_copy_outlined,
      leadingIconTone: AppIconTone.primary,
      title: l10n.uploadLibrarySetting,
      tooltip: l10n.uploadLibrarySettingTooltip,
      choices: [for (final o in options) o.value],
      label: (id) => labels[id] ?? '',
      value: chosen.hasValue ? (chosen.value?.id ?? _instanceDefault) : null,
      onSelected: (id) => _select(ref, caps, id),
    );
  }
}

/// Uploads: "Target: Company" above the list, naming where new uploads
/// go; tapping it opens the choice of the upload Library. Shown only with
/// at least two Libraries the user may upload to
/// ([Capabilities.canChooseUploadLibrary]).
class UploadLibraryTargetLine extends ConsumerWidget {
  const UploadLibraryTargetLine({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final caps = ref.watch(capabilitiesProvider).current;
    final chosen = ref.watch(uploadLibraryProvider);
    if (caps == null || !caps.canChooseUploadLibrary || !chosen.hasValue) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    final options = _options(l10n, caps, chosen.value);
    final selected = chosen.value?.id ?? _instanceDefault;
    final index = options.indexWhere((o) => o.value == selected);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: AppMenuAnchor<int>(
        options: options,
        selectedIndex: index < 0 ? null : index,
        onSelected: (id) => _select(ref, caps, id),
        builder: (context, toggle, focusNode) => ActionChip(
          focusNode: focusNode,
          tooltip: l10n.uploadLibrarySettingTooltip,
          onPressed: toggle,
          avatar: const Icon(Icons.folder_copy_outlined),
          label: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  l10n.uploadLibraryTarget(
                    uploadLibraryLabel(l10n, caps, chosen.value),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Icon(Icons.arrow_drop_down),
            ],
          ),
        ),
      ),
    );
  }
}
