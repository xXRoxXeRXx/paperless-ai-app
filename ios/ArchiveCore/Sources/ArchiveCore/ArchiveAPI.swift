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

  init?(_ json: Any?) {
    guard let json = json as? [String: Any], let id = json["id"] as? Int else { return nil }
    self.id = id
    title = json["title"] as? String ?? ""
    date = Self.date(json["created"]) ?? Self.date(json["added"])
    mimeType = json["mime_type"] as? String
    modified = json["modified"] as? String ?? ""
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
  /// The archived PDF when there is one, or the `original` file.
  func download(
    _ id: Int, original: Bool, into directory: URL, onStart: @escaping (Progress) -> Void
  ) async throws -> URL
}

func archiveAPI(
  for account: FilesAccount.Connection, configuration: URLSessionConfiguration = .ephemeral
) throws -> ArchiveAPI {
  switch account.instanceType {
  case .paperlessAi: return try PaperlessAiAPI(account, configuration: configuration)
  case .paperlessNgx: return try PaperlessNgxAPI(account, configuration: configuration)
  }
}
