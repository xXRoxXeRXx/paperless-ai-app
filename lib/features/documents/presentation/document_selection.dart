import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The Document opened from the Document list, shown beside the list on
/// wide screens and in its place on narrow ones; null while none is open.
///
/// Held outside the widgets so the selection survives a rotation that
/// switches between the two layouts. Forgotten when the list closes.
class DocumentSelection extends Notifier<int?> {
  @override
  int? build() => null;

  void open(int documentId) => state = documentId;

  void close() => state = null;
}

final documentSelectionProvider =
    NotifierProvider.autoDispose<DocumentSelection, int?>(
      DocumentSelection.new,
    );
