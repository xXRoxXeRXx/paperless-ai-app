import '../../../core/upload/upload_queue_store.dart';
import '../../../core/upload/watched_folder_store.dart';

/// Which queued files may be sent on the network the device is on now: the
/// one rule the app and the background run share.
///
/// On an unmetered network, all of them. On a metered one, files the user
/// chose, and files from a Watched Folder that may use mobile data
/// ([WatchedFolderState.idsAllowingMetered], which also says what holds for
/// a folder removed since).
class UploadNetworkRule {
  const UploadNetworkRule._(this._metered, this._allowingMetered);

  /// The rule for a [metered] network or not, with the settings [folders]
  /// holds now.
  static Future<UploadNetworkRule> read(
    WatchedFolderStore folders, {
    required bool metered,
  }) async => UploadNetworkRule._(
    metered,
    metered ? (await folders.read()).idsAllowingMetered : const {},
  );

  final bool _metered;

  /// The ids of the Watched Folders that may use a metered network.
  final Set<String> _allowingMetered;

  /// Whether a file from [origin] may be sent now; null for a file the
  /// user chose.
  bool allows(UploadOrigin? origin) =>
      !_metered || origin == null || _allowingMetered.contains(origin.folderId);
}
