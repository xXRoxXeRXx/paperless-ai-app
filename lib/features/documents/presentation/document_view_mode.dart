import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/preferences/preference_store.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../l10n/generated/app_localizations.dart';

/// How the Document list displays its Documents.
enum DocumentViewMode { list, grid }

/// The user's choice of list or grid for the Document list. Defaults to
/// [DocumentViewMode.list] and is kept for the next app start. Read the
/// current mode through [documentViewModeProvider].
final documentViewModeControllerProvider =
    AsyncNotifierProvider<EnumPreference<DocumentViewMode>, DocumentViewMode>(
      () => EnumPreference(
        key: 'documents_view_mode',
        values: DocumentViewMode.values,
        fallback: DocumentViewMode.list,
      ),
    );

/// The Document view mode to show: the user's choice, or list while it loads.
final documentViewModeProvider = Provider<DocumentViewMode>(
  (ref) =>
      ref.watch(documentViewModeControllerProvider).value ??
      DocumentViewMode.list,
);

/// App bar button that switches the Document list between list and grid.
class DocumentViewToggleButton extends ConsumerWidget {
  const DocumentViewToggleButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final mode = ref.watch(documentViewModeProvider);
    final isGrid = mode == DocumentViewMode.grid;
    return AppIconButton(
      icon: isGrid ? Icons.view_list_outlined : Icons.grid_view_outlined,
      tooltip: isGrid ? l10n.documentsViewList : l10n.documentsViewGrid,
      onPressed: () => ref
          .read(documentViewModeControllerProvider.notifier)
          .select(isGrid ? DocumentViewMode.list : DocumentViewMode.grid),
    );
  }
}
