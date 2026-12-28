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

  private static let rowFields = 
    "id,title,created,added,modified,mime_type,user_can_change"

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
    let (data, response) = try await answer { [http] accept in
      try await http.send(http.request(path, query: query, headers: accept))
    }
    return try InstanceHTTP.json(data, response)
  }

  /// The answer to `send`, which gets the `Accept` header to use.
  private func answer(_ request: ([String: String]) async throws -> (Data, HTTPURLResponse))
    async throws -> (Data, HTTPURLResponse)
  {
    func send(_ version: Int) async throws -> (Data, HTTPURLResponse) {
      try await request(["Accept": "application/json; version=\(version)"])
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
    return (data, response)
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
    _ id: Int, mimeType: String, into directory: URL, onStart: @escaping (Progress) -> Void
  ) async throws -> URL {
    try await http.download(
      "/api/documents/\(id)/download/", query: mimeType == ArchiveBrowser.pdf ? [:] : ["original": "true"],
      isPage: mimeType == "text/html", into: directory, onStart: onStart)
  }

  // MARK: Changes

  private func change(_ method: String, _ path: String, _ body: Any? = nil) async throws {
    let (_, response) = try await answer { [http] accept in
      var request = try http.request(path, headers: accept)
      request.httpMethod = method
      if let body {
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      }
      return try await http.send(request)
    }
    try InstanceHTTP.expectSuccess(response)
  }

  /// The checksums of the original and the archived PDF.
  func revision(of id: Int) async throws -> String? {
    let metadata = try await json("/api/documents/\(id)/metadata/") as? [String: Any]
    let original = metadata?["original_checksum"] as? String
    let archive = metadata?["archive_checksum"] as? String
    if original == nil, archive == nil { return nil }
    return "\(original ?? "")/\(archive ?? "")"
  }

  func isOwn(_ revision: String, after before: String?, _ checksums: Checksums) -> Bool {
    let original = revision.prefix { $0 != "/" }.lowercased()
    return revision == before || original == checksums.sha256 || original == checksums.md5
  }

  func isStored(_ checksums: Checksums, in id: Int) async throws -> Bool {
    guard let revision = try await revision(of: id) else { return false }
    return isOwn(revision, after: nil, checksums)
  }

  func rename(_ id: Int, title: String) async throws {
    try await change("PATCH", "/api/documents/\(id)/", ["title": title])
  }

  func delete(_ id: Int) async throws {
    try await change("DELETE", "/api/documents/\(id)/")
  }

  /// Paperless-ngx knows no `key` and no Libraries: `find` and `task` keep
  /// a retry from adding the file twice.
  func add(
    _ file: URL, name: String, library: Int?, key: String, directory: URL,
    onStart: @escaping (Progress) -> Void
  ) async throws -> SentFile {
    try await send(
      file, name: name, to: "/api/documents/post_document/", directory: directory,
      onStart: onStart)
  }

  func replace(
    _ id: Int, with file: URL, name: String, directory: URL,
    onStart: @escaping (Progress) -> Void
  ) async throws -> SentFile {
    try await send(
      file, name: name, to: "/api/documents/\(id)/update_version/", directory: directory,
      onStart: onStart)
  }

  private func send(
    _ file: URL, name: String, to path: String, directory: URL,
    onStart: @escaping (Progress) -> Void
  ) async throws -> SentFile {
    let (data, response) = try await answer { [http] accept in
      try await http.upload(
        path, field: "document", file: file, name: name, headers: accept, directory: directory,
        onStart: onStart)
    }
    if response.statusCode == 400 { throw ArchiveError.fileRefused }
    guard let task = try InstanceHTTP.json(data, response) as? String, !task.isEmpty else {
      throw ArchiveError.notAnInstance
    }
    return .task(task)
  }

  func task(_ id: String) async throws -> TaskState {
    let json = try await self.json("/api/tasks/", ["task_id": id])
    guard let tasks = json as? [Any] ?? (json as? [String: Any])?["results"] as? [Any] else {
      throw ArchiveError.notAnInstance
    }
    return tasks.first.map(Self.state) ?? .unknown
  }

  /// The same reading of a task as paperless_ngx_upload_json.dart.
  static func state(_ json: Any) -> TaskState {
    guard let json = json as? [String: Any] else { return .running }
    func number(_ value: Any?) -> Int? { value as? Int ?? (value as? String).flatMap(Int.init) }
    switch (json["status"] as? String)?.uppercased() {
    case "SUCCESS":
      let related = json["related_document_ids"] as? [Any]
      return .stored(number(related?.first ?? json["related_document"]))
    case "FAILURE":
      if let id = number((json["result_data"] as? [String: Any])?["duplicate_of"]) {
        return .duplicate(id)
      }
      let text = json["result"] as? String ?? json["result_message"] as? String ?? ""
      guard text.lowercased().contains("duplicate") else { return .failed }
      let reference = text.range(of: #"#\d+"#, options: .regularExpression)
      return .duplicate(reference.flatMap { Int(text[$0].dropFirst()) })
    case "REVOKED": return .failed
    default: return .running
    }
  }

  /// Release 3.x keeps SHA-256 checksums, 2.x MD5.
  func find(_ checksums: Checksums) async throws -> Int? {
    for checksum in [checksums.sha256, checksums.md5] {
      do {
        let (rows, _) = try await page(
          "/api/documents/", ["checksum__iexact": checksum, "fields": "id"], cursor: nil, limit: 1)
        if let id = (rows.first as? [String: Any])?["id"] as? Int { return id }
      } catch ArchiveError.forbidden {
        return nil
      }
    }
    return nil
  }
}
