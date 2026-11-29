import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import '../../../core/connection/connection_controller.dart';
import 'document_delete.dart';
import 'document_list_controller.dart';

/// State of multiselect mode in the Document list and grid.
class DocumentMultiselectState {
  const DocumentMultiselectState({
    this.selectedIds = const {},
    this.isDeleting = false,
  });

  final Set<int> selectedIds;
  final bool isDeleting;

  bool get isActive => selectedIds.isNotEmpty;
  int get count => selectedIds.length;
  bool isSelected(int id) => selectedIds.contains(id);
}

/// Manages multiselect mode in the Document overview. Resets automatically
/// when the connection or query changes.
class DocumentMultiselectController extends Notifier<DocumentMultiselectState> {
  @override
  DocumentMultiselectState build() {
    ref.watch(instanceClientProvider);
    ref.watch(documentQueryProvider);
    return const DocumentMultiselectState();
  }

  /// Starts multiselect mode with [id] selected.
  void start(int id) {
    if (state.isDeleting) return;
    state = DocumentMultiselectState(selectedIds: {id});
  }

  /// Toggles [id] in the current selection. Exits multiselect automatically
  /// when the last selected Document is deselected.
  void toggle(int id) {
    if (state.isDeleting) return;
    final next = Set<int>.of(state.selectedIds);
    if (!next.remove(id)) {
      next.add(id);
    }
    state = DocumentMultiselectState(selectedIds: next);
  }

  /// Selects all [ids] (for example every currently loaded deletable Document).
  void selectAll(Iterable<int> ids) {
    if (state.isDeleting) return;
    state = DocumentMultiselectState(selectedIds: Set<int>.of(ids));
  }

  /// Clears the selection and exits multiselect mode.
  void clear() {
    if (state.isDeleting) return;
    state = const DocumentMultiselectState();
  }

  /// Permanently deletes the selected Documents best-effort. Selection
  /// changes are ignored meanwhile; afterwards only the Documents that
  /// failed stay selected, so multiselect ends when all succeed. Null when
  /// nothing is selected or a delete is already running.
  Future<BatchDeleteResult?> deleteSelected() async {
    if (!state.isActive || state.isDeleting) return null;
    final ids = state.selectedIds.toList();
    state = DocumentMultiselectState(
      selectedIds: state.selectedIds,
      isDeleting: true,
    );
    final result = await ref.read(documentDeleterProvider).deleteAll(ids);
    if (ref.mounted) {
      state = DocumentMultiselectState(selectedIds: Set<int>.of(result.failed));
    }
    return result;
  }
}

final documentMultiselectProvider =
    NotifierProvider.autoDispose<
      DocumentMultiselectController,
      DocumentMultiselectState
    >(DocumentMultiselectController.new);

/// Whether multiselect mode is currently active.
final documentMultiselectActiveProvider = Provider.autoDispose<bool>(
  (ref) => ref.watch(documentMultiselectProvider.select((s) => s.isActive)),
);

/// Whether Document [documentId] is currently checked in multiselect mode.
ProviderListenable<bool> documentIsMultiSelected(int documentId) =>
    documentMultiselectProvider.select((s) => s.isSelected(documentId));
