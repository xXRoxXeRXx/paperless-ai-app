import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../preferences/preference_store.dart';

/// Tracks whether the app has run since it was installed.
///
/// Kept in the [PreferenceStore], which an uninstall clears. The Keychain
/// survives an uninstall on iOS, so a missing marker means leftover
/// credentials belong to an earlier install.
class InstallMarker {
  const InstallMarker(this._prefs);

  static const key = 'has_launched';

  final PreferenceStore _prefs;

  Future<bool> hasLaunched() async => await _prefs.getBool(key) ?? false;

  Future<void> markLaunched() => _prefs.setBool(key, true);
}

/// The install marker, backed by [preferenceStoreProvider].
final installMarkerProvider = Provider<InstallMarker>(
  (ref) => InstallMarker(ref.watch(preferenceStoreProvider)),
);
