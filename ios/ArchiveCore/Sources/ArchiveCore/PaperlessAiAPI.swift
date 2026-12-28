import Foundation

/// The Paperless-AI API: the API Key in `x-api-key`, cursor-paged lists.
final class PaperlessAiAPI: ArchiveAPI {
  private let http: InstanceHTTP

  init(_ account: FilesAccount.Connection, configuration: URLSessionConfiguration = .ephemeral)
    throws
  {
    http = try InstanceHTTP(
      account,
      headers: ["x-api-key": account.apiKey, "Accept": "application/json"],
      configuration: configuration)
  }

  private func json(_ path: String, _ query: [String: String] = [:]) async throws -> Any {
    let (data, response) = try await http.send(http.request(path, query: query))
    return try InstanceHTTP.json(data, response)
  }

  func query(for folder: FolderId) -> [String: String] {
    var query = ["sort": "-created"]
    if let id = folder.id {
      switch folder.kind {
      case .library: query["library"] = "\(id)"
      case .correspondent: query["correspondent"] = "\(id)"
      case .documentType: query["documentType"] = "\(id)"
      case .tag: query["tags"] = "\(id)"
      default: break
      }
    }
    if let library = folder.libraryId { query["library"] = "\(library)" }
    return query
  }

  func documents(_ query: [String: String], cursor: String?, limit: Int) async throws
    -> DocumentPage
  {
    var query = query
    query["limit"] = "\(limit)"
    query["cursor"] = cursor
    guard let page = try await json("/api/documents", query) as? [String: Any],
      let results = page["results"] as? [Any]
    else { throw ArchiveError.notAnInstance }
    let next = page["nextCursor"] as? String
    return DocumentPage(
      rows: results.compactMap { DocumentRow($0) }, next: next?.isEmpty == false ? next : nil)
  }

  func document(_ id: Int) async throws -> DocumentRow {
    guard let row = DocumentRow(try await json("/api/documents/\(id)")) else {
      throw ArchiveError.notAnInstance
    }
    return row
  }

  func savedViews() async throws -> [SavedView] {
    (try await json("/api/saved-views") as? [Any] ?? []).compactMap(Self.savedView)
  }

  /// A view's `filter` holds the parameters of the Document list; they are
  /// sent as they are stored.
  static func savedView(_ json: Any) -> SavedView? {
    guard let json = json as? [String: Any], let id = json["id"] as? Int,
      let name = (json["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
      !name.isEmpty
    else { return nil }
    return SavedView(id: id, name: name, query: parameters(json["filter"]))
  }

  private static func parameters(_ filter: Any?) -> [String: String]? {
    guard let filter, !(filter is NSNull) else { return [:] }
    guard let filter = filter as? [String: Any] else { return nil }
    var parameters: [String: String] = [:]
    for (key, value) in filter where key != "cursor" && key != "limit" {
      switch value {
      case is NSNull: continue
      case let text as String: parameters[key] = text
      case let number as NSNumber:
        // JSON booleans are numbers to Foundation.
        parameters[key] =
          CFGetTypeID(number) == CFBooleanGetTypeID()
          ? (number.boolValue ? "true" : "false") : number.stringValue
      default: return nil
      }
    }
    return parameters
  }

  func metadata(_ list: FolderId.Kind) async throws -> [NamedItem] {
    let key: String
    switch list {
    case .correspondents: key = "correspondents"
    case .documentTypes: key = "documentTypes"
    default: key = "tags"
    }
    let json = try await json("/api/metadata") as? [String: Any]
    return (json?[key] as? [Any] ?? []).compactMap {
      guard let item = $0 as? [String: Any], let id = item["id"] as? Int,
        let name = item["name"] as? String
      else { return nil }
      return NamedItem(id: id, name: name, libraryId: item["library_id"] as? Int)
    }
  }

  func thumbnail(_ id: Int) async throws -> Data {
    try await http.binary("/api/documents/\(id)/thumb")
  }

  func download(
    _ id: Int, original: Bool, into directory: URL, onStart: @escaping (Progress) -> Void
  ) async throws -> URL {
    try await http.download(
      "/api/documents/\(id)/file", query: original ? ["original": "true"] : [:],
      into: directory, onStart: onStart)
  }
}
