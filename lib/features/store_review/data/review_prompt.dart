import '../../../core/clock/iso_day.dart';
import '../../../core/preferences/preference_store.dart';
import '../../../core/storage/serial_queue.dart';
import '../../../core/store_review/store_review.dart';

/// Decides when to ask for a store review: after a manual upload, once the
/// user has used the app for a while and nothing went wrong since it was
/// started (ADR 0011). What it counts stays on the device.
class ReviewPrompt {
  ReviewPrompt({
    required this._preferences,
    required this._store,
    required this._now,
    required this._appVersion,
    required this._isForeground,
  });

  /// Manual uploads the Instance must have accepted, in total.
  static const minUploads = 5;

  /// Calendar days on which the app must have been in the foreground.
  static const minActiveDays = 7;

  /// The least time between two requests.
  static const cooldown = Duration(days: 90);

  static const uploadsKey = 'review_manual_uploads';
  static const activeDaysKey = 'review_active_days';
  static const lastActiveDayKey = 'review_last_active_day';
  static const requestedAtKey = 'review_requested_at';
  static const requestedVersionKey = 'review_requested_version';

  final PreferenceStore _preferences;
  final StoreReview _store;
  final DateTime Function() _now;

  /// The installed version with its build number.
  final Future<String> Function() _appVersion;
  final bool Function() _isForeground;

  final _queue = SerialQueue();
  var _problem = false;

  /// The app came to the foreground: counts today, once.
  Future<void> noteForeground() => _queue.run(() async {
    final today = formatIsoDay(_now());
    if (await _preferences.getString(lastActiveDayKey) == today) return;
    await _preferences.setString(lastActiveDayKey, today);
    await _increment(activeDaysKey);
  });

  /// An upload or a sign-in failed: no request until the next app start.
  void noteProblem() => _problem = true;

  /// The Instance accepted a file the user chose: counts it, and asks for a
  /// review if this is a good moment.
  Future<void> noteManualUpload() => _queue.run(() async {
    await _increment(uploadsKey);
    if (!await _isGoodMoment()) return;
    final version = await _appVersion();
    if (await _preferences.getString(requestedVersionKey) == version) return;
    // Last, as they may have changed meanwhile.
    if (_problem || !_isForeground()) return;
    // Kept first: the OS never tells whether its prompt appeared.
    await _preferences.setInt(requestedAtKey, _now().millisecondsSinceEpoch);
    await _preferences.setString(requestedVersionKey, version);
    await _store.requestReview();
  });

  Future<bool> _isGoodMoment() async {
    if (_problem) return false;
    if (await _count(uploadsKey) < minUploads) return false;
    if (await _count(activeDaysKey) < minActiveDays) return false;
    final requestedAt = await _preferences.getInt(requestedAtKey);
    if (requestedAt != null) {
      final last = DateTime.fromMillisecondsSinceEpoch(requestedAt);
      if (_now().difference(last) < cooldown) return false;
    }
    return _store.isStoreInstall();
  }

  Future<int> _count(String key) async => await _preferences.getInt(key) ?? 0;

  Future<void> _increment(String key) async =>
      _preferences.setInt(key, await _count(key) + 1);
}
