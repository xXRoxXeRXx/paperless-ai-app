import Foundation

/// One Document as the lists of both APIs give it.
struct DocumentRow: Equatable {
  let id: Int
  let title: String
  /// The document's own date, or else when it was added.
  let date: Date?
  let mimeType: String?
  /// Changes with the Document, its file included.
  let modified: String
  let libraryId: Int?
  /// The Document's own permission; nil where there is none.
  let userCanChange: Bool?

  init?(_ json: Any?) {
    guard let json = json as? [String: Any], let id = json["id"] as? Int else { return nil }
    self.id = id
    title = json["title"] as? String ?? ""
    date = Self.date(json["created"]) ?? Self.date(json["added"])
    mimeType = json["mime_type"] as? String
    modified = json["modified"] as? String ?? ""
    libraryId = json["library_id"] as? Int
    userCanChange = json["user_can_change"] as? Bool
  }

  /// A plain day as local midnight, or an ISO 8601 time.
  static func date(_ value: Any?) -> Date? {
    guard let text = value as? String else { return nil }
    let parts = text.split(separator: "-")
    if text.count == 10, parts.count == 3 {
      let numbers = parts.compactMap { Int($0) }
      guard numbers.count == 3 else { return nil }
      return Calendar(identifier: .gregorian)
        .date(from: DateComponents(year: numbers[0], month: numbers[1], day: numbers[2]))
    }
    // Fractions of any length: the formatter takes three digits only.
    let whole = text.replacingOccurrences(
      of: #"\.\d+"#, with: "", options: .regularExpression)
    return ISO8601DateFormatter().date(from: whole)
  }
}

struct DocumentPage: Equatable {
  let rows: [DocumentRow]
  let next: String?
}

/// A tag, correspondent or document type, or a Saved View.
struct NamedItem: Equatable {
  let id: Int
  let name: String
  var libraryId: Int?
}

struct SavedView: Equatable {
  let id: Int
  let name: String
  /// What the view asks the Document list for; nil when it uses a filter
  /// that cannot be applied, and then it is left out.
  let query: [String: String]?
}

/// What became of a file sent to the Instance.
enum SentFile: Equatable {
  /// It is this Document, which may have had the file before.
  case document(Int, isNew: Bool)
  /// This task stores it.
  case task(String)
  /// Passed on; the Instance does not say where to.
  case taken
}

enum TaskState: Equatable {
  case running
  /// The Instance does not list the task (any more).
  case unknown
  case stored(Int?)
  /// The file is one this Document already has.
  case duplicate(Int?)
  case failed
}

struct Checksums: Equatable {
  let sha256: String
  let md5: String
}

/// What the extension asks an Instance. One implementation per Instance
/// Type; the paths and parameters are those of the Dart repositories.
protocol ArchiveAPI: AnyObject {
  /// The parameters of the Document list for a folder other than a Saved
  /// View, newest first.
  func query(for folder: FolderId) -> [String: String]
  func documents(_ query: [String: String], cursor: String?, limit: Int) async throws
    -> DocumentPage
  func document(_ id: Int) async throws -> DocumentRow
  func savedViews() async throws -> [SavedView]
  /// The items of `list`: `.tags`, `.correspondents` or `.documentTypes`.
  func metadata(_ list: FolderId.Kind) async throws -> [NamedItem]
  func thumbnail(_ id: Int) async throws -> Data
  /// The file of the type `mimeType`: for a PDF the archived one, when there
  /// is one, for any other type the original.
  func download(
    _ id: Int, mimeType: String, into directory: URL, onStart: @escaping (Progress) -> Void
  ) async throws -> URL

  /// Names the current file of a Document; nil when the Instance does not
  /// tell.
  func revision(of id: Int) async throws -> String?
  /// Whether `revision` can only be the one that a file with `checksums`
  /// got when it replaced the revision `before`, or `before` itself.
  func isOwn(_ revision: String, after before: String?, _ checksums: Checksums) -> Bool
  /// Whether the Document `id` has got the file with `checksums`.
  func isStored(_ checksums: Checksums, in id: Int) async throws -> Bool
  func rename(_ id: Int, title: String) async throws
  /// Deletes the Document as the app does.
  func delete(_ id: Int) async throws
  /// Adds `file` as a Document. The same `key` never adds it twice, where
  /// the Instance knows such keys.
  func add(
    _ file: URL, name: String, library: Int?, key: String, directory: URL,
    onStart: @escaping (Progress) -> Void
  ) async throws -> SentFile
  /// Stores `file` as the new version of the Document `id`.
  func replace(
    _ id: Int, with file: URL, name: String, directory: URL,
    onStart: @escaping (Progress) -> Void
  ) async throws -> SentFile
  func task(_ id: String) async throws -> TaskState
  /// A Document that has the file.
  func find(_ checksums: Checksums) async throws -> Int?
}

func archiveAPI(
  for account: FilesAccount.Connection, configuration: URLSessionConfiguration = .ephemeral
) throws -> ArchiveAPI {
  switch account.instanceType {
  case .paperlessAi: return try PaperlessAiAPI(account, configuration: configuration)
  case .paperlessNgx: return try PaperlessNgxAPI(account, configuration: configuration)
  }
}
