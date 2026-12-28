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
    let json = try await self.json("/api/metadata") as? [String: Any]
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
    _ id: Int, mimeType: String, into directory: URL, onStart: @escaping (Progress) -> Void
  ) async throws -> URL {
    try await http.download(
      "/api/documents/\(id)/file", query: mimeType == ArchiveBrowser.pdf ? [:] : ["original": "true"],
      isPage: mimeType == "text/html", into: directory, onStart: onStart)
  }

  // MARK: Changes

  private func change(_ method: String, _ path: String, _ body: Any? = nil) async throws
    -> (Data, HTTPURLResponse)
  {
    var request = try http.request(path)
    request.httpMethod = method
    if let body {
      request.httpBody = try JSONSerialization.data(withJSONObject: body)
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    }
    return try await http.send(request)
  }

  func revision(of id: Int) async throws -> String? {
    let document = try await json("/api/documents/\(id)") as? [String: Any]
    return (document?["current_version"] as? Int).map(String.init)
  }

  /// Paperless-AI counts the versions of a Document.
  func isOwn(_ revision: String, after before: String?, _ checksums: Checksums) -> Bool {
    guard let before = before.flatMap(Int.init), let revision = Int(revision) else { return false }
    return revision == before || revision == before + 1
  }

  func isStored(_ checksums: Checksums, in id: Int) async throws -> Bool {
    try await find(checksums) == id
  }

  func rename(_ id: Int, title: String) async throws {
    let (_, response) = try await change("PATCH", "/api/documents/\(id)", ["title": title])
    try InstanceHTTP.expectSuccess(response)
  }

  func delete(_ id: Int) async throws {
    let (_, response) = try await change("DELETE", "/api/documents/\(id)")
    try InstanceHTTP.expectSuccess(response)
  }

  func add(
    _ file: URL, name: String, library: Int?, key: String, directory: URL,
    onStart: @escaping (Progress) -> Void
  ) async throws -> SentFile {
    let (data, response) = try await http.upload(
      "/api/documents/upload", field: "file", file: file, name: name,
      fields: library.map { ["libraryId": "\($0)"] } ?? [:], headers: ["Idempotency-Key": key],
      directory: directory, onStart: onStart)
    return try Self.sent(try InstanceHTTP.json(data, response))
  }

  func replace(
    _ id: Int, with file: URL, name: String, directory: URL,
    onStart: @escaping (Progress) -> Void
  ) async throws -> SentFile {
    let (data, response) = try await http.upload(
      "/api/documents/\(id)/versions", field: "file", file: file, name: name,
      directory: directory, onStart: onStart)
    return try Self.sent(try InstanceHTTP.json(data, response))
  }

  static func sent(_ json: Any) throws -> SentFile {
    guard let results = (json as? [String: Any])?["results"] as? [Any],
      let result = results.first as? [String: Any]
    else { throw ArchiveError.notAnInstance }
    let id = result["documentId"] as? Int ?? result["document_id"] as? Int
    switch (result["status"] as? String, id) {
    case ("stored", let id?): return .document(id, isNew: true)
    case ("duplicate", let id?): return .document(id, isNew: false)
    case ("duplicate", nil), ("forwarded", _): return .taken
    case ("rejected", _), ("failed", _): throw ArchiveError.fileRefused
    default: throw ArchiveError.notAnInstance
    }
  }

  /// Paperless-AI names Documents, never tasks.
  func task(_ id: String) async throws -> TaskState { throw ArchiveError.notFound }

  func find(_ checksums: Checksums) async throws -> Int? {
    let (data, response) = try await change(
      "POST", "/api/documents/lookup", ["sha256": [checksums.sha256]])
    // Companion Mode in front of Paperless-ngx 2.x cannot tell.
    if response.statusCode == 409 { return nil }
    let found = try InstanceHTTP.json(data, response) as? [String: Any]
    return found?[checksums.sha256] as? Int
  }
}
