import '../../../core/preferences/preference_store.dart';

/// Left by the engine behind Android's file picker for the app: a file
/// another app changed was kept as a new Document, and no notification
/// could say so. Names no Document and no Account.
class ChangeKeptNotice {
  const ChangeKeptNotice(this._preferences);

  static const _key = 'provider_change_kept';

  final PreferenceStore _preferences;

  Future<void> leave() => _preferences.setBool(_key, true);

  /// Whether there is one, which is then gone.
  Future<bool> take() async {
    if (await _preferences.getBool(_key) != true) return false;
    await _preferences.remove(_key);
    return true;
  }
}
