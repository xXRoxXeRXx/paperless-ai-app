import Foundation

/// A change made through the Files app, left for the app to refresh its
/// views. One file each, so that neither process waits for the other.
struct ArchiveChange: Codable, Equatable {
  /// The names of `ArchiveChangeKind` in archive_change_signal.dart.
  enum Kind: String, Codable {
    case added
    case details
    case file
    case deleted
  }

  let documentId: Int
  let kind: Kind

  private static func folder(_ directory: URL?) -> URL? {
    directory?.appendingPathComponent("changes", isDirectory: true)
  }

  func leave(in directory: URL?) {
    JSONFile.write(
      self, to: Self.folder(directory)?.appendingPathComponent("\(UUID().uuidString).json"))
  }

  /// The changes left in `directory`, each once.
  static func take(from directory: URL?) -> [ArchiveChange] {
    guard let folder = Self.folder(directory),
      let files = try? FileManager.default.contentsOfDirectory(
        at: folder, includingPropertiesForKeys: nil)
    else { return [] }
    return files.compactMap { file in
      do {
        let change: ArchiveChange? = try JSONFile.read(file)
        try? FileManager.default.removeItem(at: file)
        return change
      } catch {
        // It cannot be read now, and is left for the next time.
        return nil
      }
    }
  }
}
