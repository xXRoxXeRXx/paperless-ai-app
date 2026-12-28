import XCTest

@testable import ArchiveCore

final class InstanceHTTPTests: XCTestCase {
  private func http(_ connection: FilesAccount.Connection, headers: [String: String] = [:]) throws
    -> InstanceHTTP
  {
    try InstanceHTTP(connection, headers: headers, configuration: StubInstance.configuration)
  }

  private func failure(_ work: () async throws -> Void) async -> Error? {
    do {
      try await work()
      return nil
    } catch {
      return error
    }
  }

  func testTheOwnHeadersWinOverProxyHeaders() throws {
    let request = try http(
      connection(proxyHeaders: ["X-API-KEY": "proxy", "CF-Access": "token"]),
      headers: ["x-api-key": "secret"]
    ).request("/api/documents")
    XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), "secret")
    XCTAssertEqual(request.value(forHTTPHeaderField: "CF-Access"), "token")
  }

  func testKeepsThePathOfTheInstanceAndEncodesPlus() throws {
    let request = try http(connection(url: "https://archive.example/paperless"))
      .request("/api/documents", query: ["query": "a+b c&d"])
    XCTAssertEqual(
      request.url?.absoluteString,
      "https://archive.example/paperless/api/documents?query=a%2Bb%20c%26d")
  }

  func testPlainHttpAndUnreadableCertificatesAreRefused() {
    XCTAssertThrowsError(try http(connection(url: "http://192.168.1.2"))) {
      XCTAssertEqual($0 as? ArchiveError, .unsupportedConnection)
    }
    let certificate = FilesAccount.Certificate(pkcs12: "AAAA", password: "x")
    XCTAssertThrowsError(try http(connection(certificate: certificate))) {
      XCTAssertEqual($0 as? ArchiveError, .unsupportedConnection)
    }
  }

  func testARedirectIsNotFollowed() async throws {
    StubInstance.answer { _ in
      .init(status: 302, headers: ["Location": "https://elsewhere.example/login"])
    }
    let api = try PaperlessAiAPI(connection(), configuration: StubInstance.configuration)
    let error = await failure { _ = try await api.document(1) }
    XCTAssertEqual(error as? ArchiveError, .notAnInstance)
    XCTAssertEqual(StubInstance.requests.map { $0.url?.host }, ["archive.example"])
  }

  func testStatusAndNetworkErrorsAreTold() async throws {
    let api = try PaperlessAiAPI(connection(), configuration: StubInstance.configuration)
    for (status, expected) in [
      (401, ArchiveError.notSignedIn), (403, .forbidden), (404, .notFound), (429, .unreachable),
      (502, .unreachable), (400, .refused(status: 400)),
    ] {
      StubInstance.answer { _ in .json("{}", status: status) }
      let error = await failure { _ = try await api.document(1) }
      XCTAssertEqual(error as? ArchiveError, expected)
    }
    StubInstance.answer { _ in throw URLError(.timedOut) }
    let slow = await failure { _ = try await api.document(1) }
    XCTAssertEqual(slow as? ArchiveError, .unreachable)
    StubInstance.answer { _ in throw URLError(.serverCertificateUntrusted) }
    let untrusted = await failure { _ = try await api.document(1) }
    XCTAssertEqual(untrusted as? ArchiveError, .certificate)
  }

  func testAFileIsDownloadedToDiskAndAPageIsNone() async throws {
    let directory = FileManager.default.temporaryDirectory
    let api = try PaperlessAiAPI(connection(), configuration: StubInstance.configuration)
    StubInstance.answer { _ in .file("%PDF-1.7") }
    var started = false
    let file = try await api.download(7, mimeType: "image/png", into: directory) { _ in started = true }
    defer { try? FileManager.default.removeItem(at: file) }
    XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "%PDF-1.7")
    XCTAssertTrue(started)
    XCTAssertEqual(StubInstance.requests.first?.path, "/api/documents/7/file")
    XCTAssertEqual(StubInstance.requests.first?.query, ["original": "true"])

    StubInstance.answer { _ in .file("<html>", type: "text/html; charset=utf-8") }
    let error = await failure {
      _ = try await api.download(7, mimeType: "application/pdf", into: directory) { _ in }
    }
    XCTAssertEqual(error as? ArchiveError, .notAnInstance)
  }
}
