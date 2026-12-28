import Foundation

/// Where the app and the Files app extension meet.
enum FilesShared {
  static let appGroup = "group.io.github.xxroxxerxx.paperlessAi"

  /// The Keychain group of the published Accounts, with the team's prefix:
  /// only the app and the extension are in it.
  static var keychainGroup: String? {
    Bundle.main.object(forInfoDictionaryKey: "FilesKeychainGroup") as? String
  }

  /// What the extension keeps about the Account `id`: ids, versions and
  /// checksums only. The app deletes it with the location.
  static func directory(of id: String) -> URL? {
    directory?.appendingPathComponent(id, isDirectory: true)
  }

  private static var directory: URL? {
    FileManager.default
      .containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
      .appendingPathComponent("file_locations", isDirectory: true)
  }

  /// Keeps those directories out of backups: on another device they would
  /// be wrong.
  static func excludeFromBackup() throws {
    guard var directory else { return }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try directory.setResourceValues(values)
  }

  /// Posted when the extension has changed something in the archive.
  static let changeNotification = "io.github.xxroxxerxx.paperlessAi.files.changed"
}
