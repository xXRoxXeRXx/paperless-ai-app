import Foundation

/// What is known of changes on their way to the Instance, so that a try the
/// system repeats is not stored twice. Holds ids and checksums only.
actor WriteLog {
  /// A new file for a Document, sent but not known to be stored.
  struct Replacement: Codable, Equatable {
    let sha256: String
    /// The revision it was to replace.
    let before: String?
    var task: String?
  }

  private struct Contents: Codable {
    /// The task that adds a file, by the key of the file.
    var tasks: [String: String] = [:]
    var replacements: [Int: Replacement] = [:]
    /// The revision of the file the system has of a Document.
    var revisions: [Int: String] = [:]
  }

  private let file: URL?
  private var contents: Contents

  /// Without a `file`, it lasts as long as the log.
  init(file: URL?) {
    self.file = file
    contents = JSONFile.read(file) ?? Contents()
  }

  func task(_ key: String) -> String? { contents.tasks[key] }

  func setTask(_ task: String?, for key: String) {
    contents.tasks[key] = task
    JSONFile.write(contents, to: file)
  }

  func replacement(of id: Int) -> Replacement? { contents.replacements[id] }

  func setReplacement(_ replacement: Replacement?, of id: Int) {
    contents.replacements[id] = replacement
    JSONFile.write(contents, to: file)
  }

  func revision(of id: Int) -> String? { contents.revisions[id] }

  func setRevision(_ revision: String?, of id: Int) {
    guard contents.revisions[id] != revision else { return }
    contents.revisions[id] = revision
    JSONFile.write(contents, to: file)
  }
}
