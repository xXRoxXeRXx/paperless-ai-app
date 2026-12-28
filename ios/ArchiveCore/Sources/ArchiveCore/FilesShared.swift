import Foundation

/// Where the app and the Files app extension meet.
enum FilesShared {
  static let appGroup = "group.io.github.xxroxxerxx.paperlessAi"

  /// The Keychain group of the published Accounts, with the team's prefix:
  /// only the app and the extension are in it.
  static var keychainGroup: String? {
    Bundle.main.object(forInfoDictionaryKey: "FilesKeychainGroup") as? String
  }

  /// What the extension last told the system about the Account `id`: ids and
  /// versions only. The app deletes it with the location.
  static func snapshotFile(of id: String) -> URL? {
    FileManager.default
      .containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
      .appendingPathComponent("file_locations", isDirectory: true)
      .appendingPathComponent("\(id).json")
  }
}
