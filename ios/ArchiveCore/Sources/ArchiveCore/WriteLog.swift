import Foundation

/// What is known of changes on their way to the Instance, so that a try the
/// system repeats is not stored twice. Holds ids and checksums only.
actor WriteLog {
  /// A task of the Instance that stores a file.
  struct Started: Codable, Equatable {
    let id: String
    var since = Date()
  }

  /// A new file for a Document, sent but not known to be stored.
  struct Replacement: Codable, Equatable {
    let sha256: String
    /// The revision it was to replace.
    let before: String?
    var task: Started?
    /// The Document does not take it: it is being added as a new one.
    var isRefused = false
  }

  private struct Contents: Codable {
    /// The task that adds a file, by the key of the file.
    var tasks: [String: Started] = [:]
    var replacements: [String: Replacement] = [:]
    /// The revision of the file the system has of an entry. The same
    /// Document in two folders is two files, maybe of different age.
    var revisions: [String: String] = [:]
  }

  private let stored: StoredContents<Contents>

  /// Without a `file`, it lasts as long as the log.
  init(file: URL?) { stored = StoredContents(file: file, empty: Contents()) }

  func task(_ key: String) -> Started? { stored.value.tasks[key] }

  func setTask(_ task: Started?, for key: String) { stored.value.tasks[key] = task }

  func replacement(of entry: EntryId) -> Replacement? {
    stored.value.replacements[entry.rawValue]
  }

  func setReplacement(_ replacement: Replacement?, of entry: EntryId) {
    guard self.replacement(of: entry) != replacement else { return }
    stored.value.replacements[entry.rawValue] = replacement
  }

  func revision(of entry: EntryId) -> String? { stored.value.revisions[entry.rawValue] }

  func setRevision(_ revision: String?, of entry: EntryId) {
    guard self.revision(of: entry) != revision else { return }
    stored.value.revisions[entry.rawValue] = revision
  }

  /// The Document `id` is gone, from every folder.
  func forget(_ id: Int) {
    var contents = stored.value
    let isOther = { (key: String) in !key.hasSuffix("/doc/\(id)") }
    contents.replacements = contents.replacements.filter { isOther($0.key) }
    contents.revisions = contents.revisions.filter { isOther($0.key) }
    stored.value = contents
  }
}
