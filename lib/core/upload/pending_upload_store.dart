import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
/// the system ended it (device seam).
abstract interface class PendingUploadStore {
  /// The uploads kept; empty when there are none.
  Future<List<PendingUpload>> read();

  /// Keeps [uploads] in place of the ones kept so far.
  Future<void> write(List<PendingUpload> uploads);
}

/// Keeps the uploads in shared preferences (NSUserDefaults /
/// SharedPreferences): a few ids and file names, deleted on uninstall.
class SharedPreferencesPendingUploadStore implements PendingUploadStore {
  SharedPreferencesPendingUploadStore([SharedPreferencesAsync? prefs])
    : _prefs = prefs ?? SharedPreferencesAsync();

  static const _key = 'pending_uploads';

  final SharedPreferencesAsync _prefs;

  @override
  Future<List<PendingUpload>> read() async {
    final raw = await _prefs.getString(_key);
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

  @override
  Future<void> write(List<PendingUpload> uploads) => uploads.isEmpty
      ? _prefs.remove(_key)
      : _prefs.setString(
          _key,
          jsonEncode([for (final upload in uploads) upload.toJson()]),
        );
}

/// The pending upload store. Tests override it with a fake.
final pendingUploadStoreProvider = Provider<PendingUploadStore>(
  (ref) => SharedPreferencesPendingUploadStore(),
);
