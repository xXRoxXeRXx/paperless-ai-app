import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../preferences/preference_store.dart';

/// A Document the Built-in Archive stored whose processing had not ended
/// yet when the app last saw it.
class PendingUpload {
  const PendingUpload({required this.documentId, required this.fileName});

  final int documentId;

  /// The name of the uploaded file, to show it again.
  final String fileName;

  Map<String, Object?> toJson() => {'id': documentId, 'name': fileName};

  static PendingUpload? tryParse(Object? json) => switch (json) {
    {'id': final int id, 'name': final String name} => PendingUpload(
      documentId: id,
      fileName: name,
    ),
    _ => null,
  };

  @override
  bool operator ==(Object other) =>
      other is PendingUpload &&
      other.documentId == documentId &&
      other.fileName == fileName;

  @override
  int get hashCode => Object.hash(documentId, fileName);
}

/// Where the uploads still processing are kept across app starts, so the
/// app checks their Processing Status again on the next start even when
/// the system ended it.
///
/// Kept in the [PreferenceStore]: a few ids and file names, deleted on
/// uninstall.
class PendingUploadStore {
  const PendingUploadStore(this._prefs);

  static const key = 'pending_uploads';

  final PreferenceStore _prefs;

  /// The uploads kept; empty when there are none.
  Future<List<PendingUpload>> read() async {
    final raw = await _prefs.getString(key);
    if (raw == null) return const [];
    final Object? json;
    try {
      json = jsonDecode(raw);
    } on FormatException {
      return const [];
    }
    if (json is! List) return const [];
    return [for (final entry in json) ?PendingUpload.tryParse(entry)];
  }

  /// Keeps [uploads] in place of the ones kept so far.
  Future<void> write(List<PendingUpload> uploads) => uploads.isEmpty
      ? _prefs.remove(key)
      : _prefs.setString(
          key,
          jsonEncode([for (final upload in uploads) upload.toJson()]),
        );
}

/// The pending upload store, backed by [preferenceStoreProvider].
final pendingUploadStoreProvider = Provider<PendingUploadStore>(
  (ref) => PendingUploadStore(ref.watch(preferenceStoreProvider)),
);
