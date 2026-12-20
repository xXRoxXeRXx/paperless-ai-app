import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../connection/connection_controller.dart';
import '../credentials/account.dart';
import '../preferences/preference_store.dart';

/// The Library an upload goes to, as the app keeps it: its id, sent to the
/// Instance, and its name, shown even once the Library is gone.
class UploadLibrary {
  const UploadLibrary({required this.id, required this.name});

  final int id;
  final String name;

  Map<String, Object?> toJson() => {'id': id, 'name': name};

  static UploadLibrary? tryParse(Object? json) => switch (json) {
    {'id': final int id, 'name': final String name} => UploadLibrary(
      id: id,
      name: name,
    ),
    _ => null,
  };

  @override
  bool operator ==(Object other) =>
      other is UploadLibrary && other.id == id && other.name == name;

  @override
  int get hashCode => Object.hash(id, name);

  @override
  String toString() => 'UploadLibrary($id)';
}

/// Where one Account's upload Library is kept on the device, in the
/// [PreferenceStore]: the Library every upload from this device goes to.
/// Nothing is kept on the Instance. None means the Instance's default
/// Library.
class UploadLibraryStore {
  UploadLibraryStore(this._prefs, {String accountId = Account.legacyId})
    : key = accountScoped('upload_library', accountId);

  /// The preference key holding this Account's upload Library.
  final String key;

  final PreferenceStore _prefs;

  /// The chosen Library; null for the Instance's default Library, or when
  /// what is stored cannot be read.
  Future<UploadLibrary?> read() async {
    final raw = await _prefs.getString(key);
    if (raw == null) return null;
    try {
      return UploadLibrary.tryParse(jsonDecode(raw));
    } on FormatException {
      return null;
    }
  }

  /// Keeps [library] as the upload Library; null goes back to the
  /// Instance's default Library.
  Future<void> write(UploadLibrary? library) => library == null
      ? _prefs.remove(key)
      : _prefs.setString(key, jsonEncode(library.toJson()));

  /// Deletes the setting, as on sign-out.
  Future<void> clear() => _prefs.remove(key);
}

/// The upload Library store of the Account with the given id.
final uploadLibraryStoreForAccountProvider =
    Provider.family<UploadLibraryStore, String>(
      (ref, accountId) => UploadLibraryStore(
        ref.watch(preferenceStoreProvider),
        accountId: accountId,
      ),
    );

/// The upload Library store of the active Account.
final uploadLibraryStoreProvider = Provider<UploadLibraryStore>(
  (ref) => ref.watch(
    uploadLibraryStoreForAccountProvider(ref.watch(activeAccountIdProvider)),
  ),
);

/// The active Account's upload Library; null for the Instance's default
/// Library.
class UploadLibraryController extends AsyncNotifier<UploadLibrary?> {
  @override
  Future<UploadLibrary?> build() async {
    try {
      return await ref.watch(uploadLibraryStoreProvider).read();
    } on Object {
      // An unreadable setting must not stop uploads: they go to the
      // Instance's default Library.
      return null;
    }
  }

  /// Sends every later upload to [library]; null to the Instance's
  /// default Library.
  Future<void> select(UploadLibrary? library) async {
    // Once read, so the stored value read meanwhile does not replace it.
    await future;
    state = AsyncData(library);
    await ref.read(uploadLibraryStoreProvider).write(library);
  }
}

/// The active Account's upload Library.
final uploadLibraryProvider =
    AsyncNotifierProvider<UploadLibraryController, UploadLibrary?>(
      UploadLibraryController.new,
    );
