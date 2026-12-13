import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/preferences/preference_store.dart';
import '../data/document_query.dart';

/// The sort order last picked for the Document list, kept on the device for
/// the next app start. One setting for every Account: the sort fields are
/// the same on every Instance Type. Falls back to
/// [DocumentSort.newestCreated] until one is picked, and when the stored
/// value is unknown or unreadable.
class DocumentSortPreference extends AsyncNotifier<DocumentSort> {
  static const key = 'documents_sort';

  @override
  Future<DocumentSort> build() async {
    try {
      final stored = await ref.watch(preferenceStoreProvider).getString(key);
      return decode(stored) ?? DocumentSort.newestCreated;
    } on Object {
      // An unreadable setting must not stop the Document list.
      return DocumentSort.newestCreated;
    }
  }

  /// Applies [sort] at once and keeps it for the next app start.
  Future<void> select(DocumentSort sort) async {
    state = AsyncData(sort);
    await ref.read(preferenceStoreProvider).setString(key, encode(sort));
  }

  /// [sort] as stored, for example `added_desc`.
  static String encode(DocumentSort sort) =>
      '${sort.field.name}_${sort.descending ? 'desc' : 'asc'}';

  /// The sort stored as [value]; null when it is none.
  static DocumentSort? decode(String? value) {
    final parts = value?.split('_');
    if (parts == null || parts.length != 2) return null;
    final field = DocumentSortField.values
        .where((f) => f.name == parts[0])
        .firstOrNull;
    final descending = switch (parts[1]) {
      'desc' => true,
      'asc' => false,
      _ => null,
    };
    if (field == null || descending == null) return null;
    return DocumentSort(field, descending: descending);
  }
}

final documentSortPreferenceProvider =
    AsyncNotifierProvider<DocumentSortPreference, DocumentSort>(
      DocumentSortPreference.new,
    );
