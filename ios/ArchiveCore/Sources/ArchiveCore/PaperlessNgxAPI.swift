import Foundation

/// The Paperless-ngx API: the API Token in `Authorization`, trailing
/// slashes, page-numbered lists, and the API version pinned in `Accept`
/// (ADR 0003): 9 at first, 10 once the Instance offers it, and the other one
/// when it refuses the version sent (406).
final class PaperlessNgxAPI: ArchiveAPI {
  static let oldestVersion = 9
  static let newestVersion = 10

  /// The largest `page_size` Paperless-ngx accepts: every page of metadata
  /// costs it about as much as the whole list.
  private static let allItems = 100_000

  private static let rowFields = "id,title,created,added,modified,mime_type"

  private let http: InstanceHTTP
  private let lock = NSLock()
  private var version = PaperlessNgxAPI.oldestVersion

  init(_ account: FilesAccount.Connection, configuration: URLSessionConfiguration = .ephemeral)
    throws
  {
    http = try InstanceHTTP(
      account,
      headers: ["Authorization": "Token \(account.apiKey)", "Accept-Language": "en"],
      configuration: configuration)
  }

  private var currentVersion: Int {
    get { lock.withLock { version } }
    set { lock.withLock { version = newValue } }
  }

  private func json(_ path: String, _ query: [String: String] = [:]) async throws -> Any {
    func send(_ version: Int) async throws -> (Data, HTTPURLResponse) {
      try await http.send(
        http.request(
          path, query: query, headers: ["Accept": "application/json; version=\(version)"]))
    }
    let sent = currentVersion
    var (data, response) = try await send(sent)
    if response.statusCode == 406 {
      let other = sent == Self.oldestVersion ? Self.newestVersion : Self.oldestVersion
      (data, response) = try await send(other)
      if response.statusCode != 406 { currentVersion = other }
    }
    if let offered = response.value(forHTTPHeaderField: "X-Api-Version").flatMap(Int.init),
      offered >= Self.oldestVersion
    {
      currentVersion = min(offered, Self.newestVersion)
    }
    return try InstanceHTTP.json(data, response)
  }

  func query(for folder: FolderId) -> [String: String] {
    var query = ["ordering": "-created"]
    if let id = folder.id {
      switch folder.kind {
      case .correspondent: query["correspondent__id__in"] = "\(id)"
      case .documentType: query["document_type__id__in"] = "\(id)"
      case .tag: query["tags__id__all"] = "\(id)"
      default: break
      }
    }
    return query
  }

  func documents(_ query: [String: String], cursor: String?, limit: Int) async throws
    -> DocumentPage
  {
    var query = query
    query["fields"] = Self.rowFields
    let (results, next) = try await page("/api/documents/", query, cursor: cursor, limit: limit)
    return DocumentPage(rows: results.compactMap { DocumentRow($0) }, next: next)
  }

  private func page(
    _ path: String, _ query: [String: String], cursor: String?, limit: Int
  ) async throws -> ([Any], String?) {
    let number = cursor.flatMap(Int.init) ?? 1
    var query = query
    query["page_size"] = "\(limit)"
    if number > 1 { query["page"] = "\(number)" }
    guard let page = try await json(path, query) as? [String: Any],
      let results = page["results"] as? [Any]
    else { throw ArchiveError.notAnInstance }
    let next = page["next"] as? String
    return (results, next?.isEmpty == false ? "\(number + 1)" : nil)
  }

  /// Every entry of a list; none when the user may not see it.
  private func all(_ path: String) async throws -> [Any] {
    var items: [Any] = []
    var cursor: String?
    do {
      repeat {
        let (results, next) = try await page(path, [:], cursor: cursor, limit: Self.allItems)
        items += results
        cursor = next
      } while cursor != nil
    } catch ArchiveError.forbidden {
      return []
    }
    return items
  }

  func document(_ id: Int) async throws -> DocumentRow {
    // Without its content, which may be large.
    guard
      let row = DocumentRow(
        try await json("/api/documents/\(id)/", ["fields": Self.rowFields]))
    else { throw ArchiveError.notAnInstance }
    return row
  }

  func savedViews() async throws -> [SavedView] {
    try await all("/api/saved_views/").compactMap(PaperlessNgxSavedViews.view)
  }

  func metadata(_ list: FolderId.Kind) async throws -> [NamedItem] {
    let path: String
    switch list {
    case .correspondents: path = "/api/correspondents/"
    case .documentTypes: path = "/api/document_types/"
    default: path = "/api/tags/"
    }
    return try await all(path).compactMap {
      guard let item = $0 as? [String: Any], let id = item["id"] as? Int,
        let name = item["name"] as? String
      else { return nil }
      return NamedItem(id: id, name: name)
    }
  }

  func thumbnail(_ id: Int) async throws -> Data {
    try await http.binary("/api/documents/\(id)/thumb/")
  }

  func download(
    _ id: Int, original: Bool, into directory: URL, onStart: @escaping (Progress) -> Void
  ) async throws -> URL {
    try await http.download(
      "/api/documents/\(id)/download/", query: original ? ["original": "true"] : [:],
      into: directory, onStart: onStart)
  }
}
