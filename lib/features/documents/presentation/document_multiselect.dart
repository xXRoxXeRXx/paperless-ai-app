import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import '../../../core/connection/connection_controller.dart';
import 'document_list_controller.dart';
import 'semantic_search_controller.dart';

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
/// when the connection, query or search mode changes.
class DocumentMultiselectController extends Notifier<DocumentMultiselectState> {
  @override
  DocumentMultiselectState build() {
    ref.watch(instanceClientProvider);
    ref.watch(documentQueryProvider);
    ref.watch(searchModeProvider);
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

  /// Marks a batch delete as in progress or idle.
  void setDeleting(bool isDeleting) {
    state = DocumentMultiselectState(
      selectedIds: state.selectedIds,
      isDeleting: isDeleting,
    );
  }

  /// Finishes a batch delete, keeping only [remainingIds] selected (empty
  /// exits multiselect mode).
  void finishDeleting(Iterable<int> remainingIds) {
    state = DocumentMultiselectState(
      selectedIds: Set<int>.of(remainingIds),
      isDeleting: false,
    );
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
