import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import '../../../core/connection/connection_controller.dart';

/// The Document opened from the Document list, shown beside the list on
/// wide screens and pushed over it on narrow ones; null while none is open.
///
/// Held outside the widgets so the selection survives a rotation that
/// switches between the two layouts. Forgotten when the list closes and
/// on every connection change, such as an Account switch.
class DocumentSelection extends Notifier<int?> {
  @override
  int? build() {
    ref.watch(connectedCredentialsProvider);
    return null;
  }

  void open(int documentId) => state = documentId;

  void close() => state = null;
}

final documentSelectionProvider =
    NotifierProvider.autoDispose<DocumentSelection, int?>(
      DocumentSelection.new,
    );

/// Whether the Document [documentId] is the opened one, for marking it in
/// a list; rebuilds a watcher only when that answer changes.
ProviderListenable<bool> documentIsOpen(int documentId) =>
    documentSelectionProvider.select((id) => id == documentId);
