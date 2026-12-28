import Foundation

/// The requests to one Account's Instance. Keeps the rules of the Dart
/// transport (ADR 0003, 0005, 0007): HTTPS only, no redirect followed, the
/// secret only in a header, Proxy Headers below the protocol's own, the
/// Client Certificate only for this Instance, no cookies and no cache.
final class InstanceHTTP {
  private let base: URLComponents
  private let headers: [String: String]
  private let session: URLSession

  /// `headers` are the protocol's own; they win over the Proxy Headers.
  init(
    _ account: FilesAccount.Connection,
    headers: [String: String],
    configuration: URLSessionConfiguration = .ephemeral
  ) throws {
    guard let base = URLComponents(string: account.url), base.scheme == "https",
      base.host?.isEmpty == false
    else { throw ArchiveError.unsupportedConnection }
    self.base = base
    let credential = account.clientCertificate.flatMap(ClientIdentity.credential)
    if account.clientCertificate != nil, credential == nil {
      throw ArchiveError.unsupportedConnection
    }
    let own = Set(headers.keys.map { $0.lowercased() })
    self.headers = (account.proxyHeaders ?? [:])
      .filter { !own.contains($0.key.lowercased()) }
      .merging(headers) { _, own in own }
    configuration.httpCookieStorage = nil
    configuration.httpShouldSetCookies = false
    configuration.urlCache = nil
    configuration.urlCredentialStorage = nil
    configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
    configuration.timeoutIntervalForRequest = 30
    session = URLSession(
      configuration: configuration, delegate: SessionRules(credential), delegateQueue: nil)
  }

  /// A session keeps itself alive until it is told to end.
  deinit { session.finishTasksAndInvalidate() }

  func request(
    _ path: String, query: [String: String] = [:], headers extra: [String: String] = [:]
  ) throws -> URLRequest {
    var url = base
    url.path = base.path + path
    if !query.isEmpty {
      url.queryItems = query.sorted { $0.key < $1.key }
        .map { URLQueryItem(name: $0.key, value: $0.value) }
      // URLComponents leaves a plus as it is, which servers read as a space.
      url.percentEncodedQuery = url.percentEncodedQuery?
        .replacingOccurrences(of: "+", with: "%2B")
    }
    guard let target = url.url else { throw ArchiveError.unsupportedConnection }
    var request = URLRequest(url: target)
    for (name, value) in headers.merging(extra, uniquingKeysWith: { $1 }) {
      request.setValue(value, forHTTPHeaderField: name)
    }
    return request
  }

  /// The answer to `request`, whatever its status.
  func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
    do {
      let (data, response) = try await session.data(for: request)
      guard let http = response as? HTTPURLResponse else { throw ArchiveError.notAnInstance }
      return (data, http)
    } catch let error as URLError {
      throw Self.mapped(error)
    }
  }

  static func json(_ data: Data, _ response: HTTPURLResponse) throws -> Any {
    try expectSuccess(response)
    guard response.mimeType?.contains("json") == true,
      let json = try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)
    else { throw ArchiveError.notAnInstance }
    return json
  }

  /// A small binary answer, such as a thumbnail.
  func binary(_ path: String) async throws -> Data {
    let (data, response) = try await send(request(path, headers: ["Accept": "*/*"]))
    try Self.expectFile(response)
    return data
  }

  /// Streams the answer into a new file in `directory`. `onStart` gets the
  /// progress of the transfer. A web page is no file, but the sign-in page
  /// of a proxy, unless `isPage`.
  func download(
    _ path: String, query: [String: String] = [:], isPage: Bool = false, into directory: URL,
    onStart: @escaping (Progress) -> Void = { _ in }
  ) async throws -> URL {
    let request = try self.request(path, query: query, headers: ["Accept": "*/*"])
    let running = RunningTask()
    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        let task = session.downloadTask(with: request) { file, response, error in
          continuation.resume(
            with: Result {
              if let error = error as? URLError { throw Self.mapped(error) }
              guard error == nil, let file, let http = response as? HTTPURLResponse else {
                throw ArchiveError.unreachable
              }
              try Self.expectFile(http, isPage: isPage)
              // The system deletes `file` once this block returns.
              let target = directory.appendingPathComponent(UUID().uuidString)
              try FileManager.default.moveItem(at: file, to: target)
              return target
            })
        }
        onStart(task.progress)
        running.start(task)
      }
    } onCancel: {
      running.cancel()
    }
  }

  /// Sends `file` as the multipart field `field`, streamed from disk: the
  /// body is written into `directory` first.
  func upload(
    _ path: String, field: String, file: URL, name: String, fields: [String: String] = [:],
    headers: [String: String] = [:], directory: URL,
    onStart: @escaping (Progress) -> Void = { _ in }
  ) async throws -> (Data, HTTPURLResponse) {
    let boundary = "paperless-\(UUID().uuidString)"
    let body = directory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: body) }
    try Self.writeBody(
      to: body, boundary: boundary, field: field, file: file, name: name, fields: fields)
    var request = try self.request(path, headers: headers)
    request.httpMethod = "POST"
    request.setValue(
      "multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
    // The Instance may read the file before it answers.
    request.timeoutInterval = 300
    let running = RunningTask()
    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        let task = session.uploadTask(with: request, fromFile: body) { data, response, error in
          continuation.resume(
            with: Result {
              if let error = error as? URLError { throw Self.mapped(error) }
              guard error == nil, let data, let http = response as? HTTPURLResponse else {
                throw ArchiveError.unreachable
              }
              return (data, http)
            })
        }
        onStart(task.progress)
        running.start(task)
      }
    } onCancel: {
      running.cancel()
    }
  }

  private static func writeBody(
    to body: URL, boundary: String, field: String, file: URL, name: String,
    fields: [String: String]
  ) throws {
    guard FileManager.default.createFile(atPath: body.path, contents: nil) else {
      throw CocoaError(.fileWriteUnknown)
    }
    let output = try FileHandle(forWritingTo: body)
    defer { try? output.close() }
    var head = ""
    for (key, value) in fields.sorted(by: { $0.key < $1.key }) {
      head += "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(key)\"\r\n\r\n\(value)\r\n"
    }
    let safeName = name.replacingOccurrences(of: "\"", with: "%22")
      .components(separatedBy: .newlines).joined(separator: " ")
    head += "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(field)\"; "
    head += "filename=\"\(safeName)\"\r\nContent-Type: \(FileNames.type(of: name))\r\n\r\n"
    try output.write(contentsOf: Data(head.utf8))
    try file.readChunks { try output.write(contentsOf: $0) }
    try output.write(contentsOf: Data("\r\n--\(boundary)--\r\n".utf8))
  }

  static func expectSuccess(_ response: HTTPURLResponse) throws {
    guard (200..<300).contains(response.statusCode) else {
      throw ArchiveError(status: response.statusCode)
    }
  }

  private static func expectFile(_ response: HTTPURLResponse, isPage: Bool = false) throws {
    try expectSuccess(response)
    if !isPage, response.mimeType == "text/html" { throw ArchiveError.notAnInstance }
  }

  private static func mapped(_ error: URLError) -> Error {
    error.code == .cancelled ? CancellationError() : ArchiveError(error)
  }
}

extension URL {
  /// Hands over the file piece by piece, never as a whole.
  func readChunks(_ use: (Data) throws -> Void) throws {
    let input = try FileHandle(forReadingFrom: self)
    defer { try? input.close() }
    var more = true
    while more {
      try autoreleasepool {
        let chunk = try input.read(upToCount: 256 * 1024) ?? Data()
        more = !chunk.isEmpty
        if more { try use(chunk) }
      }
    }
  }
}

/// Follows no redirect and shows the Client Certificate when asked for one.
private final class SessionRules: NSObject, URLSessionTaskDelegate {
  private let credential: URLCredential?

  init(_ credential: URLCredential?) { self.credential = credential }

  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }

  func urlSession(
    _ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
  ) {
    if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodClientCertificate,
      let credential
    {
      completionHandler(.useCredential, credential)
    } else {
      completionHandler(.performDefaultHandling, nil)
    }
  }
}

/// A transfer that may be cancelled before it was started.
private final class RunningTask {
  private let lock = NSLock()
  private var task: URLSessionTask?
  private var cancelled = false

  func start(_ task: URLSessionTask) {
    lock.lock()
    defer { lock.unlock() }
    self.task = task
    // A task cancelled before it is resumed still completes.
    if cancelled { task.cancel() }
    task.resume()
  }

  func cancel() {
    lock.lock()
    defer { lock.unlock() }
    cancelled = true
    task?.cancel()
  }
}
