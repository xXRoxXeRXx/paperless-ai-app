import Foundation

@testable import ArchiveCore

/// Answers the requests of a session without a network.
final class StubInstance: URLProtocol {
  struct Answer {
    var status = 200
    var headers = ["Content-Type": "application/json"]
    var body = Data()

    static func json(_ text: String, status: Int = 200, headers: [String: String] = [:]) -> Answer {
      Answer(
        status: status,
        headers: headers.merging(["Content-Type": "application/json"]) { own, _ in own },
        body: Data(text.utf8))
    }

    static func file(_ text: String, type: String = "application/pdf") -> Answer {
      Answer(headers: ["Content-Type": type], body: Data(text.utf8))
    }
  }

  private static let lock = NSLock()
  private static var handler: (URLRequest) throws -> Answer = { _ in Answer(status: 500) }
  private static var received: [URLRequest] = []

  static func answer(_ handler: @escaping (URLRequest) throws -> Answer) {
    lock.withLock {
      self.handler = handler
      received = []
    }
  }

  static var requests: [URLRequest] { lock.withLock { received } }

  static var configuration: URLSessionConfiguration {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [StubInstance.self]
    return configuration
  }

  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func stopLoading() {}

  override func startLoading() {
    let handler = Self.lock.withLock {
      Self.received.append(request)
      return Self.handler
    }
    do {
      let answer = try handler(request)
      let response = HTTPURLResponse(
        url: request.url!, statusCode: answer.status, httpVersion: "HTTP/1.1",
        headerFields: answer.headers)!
      if (300..<400).contains(answer.status), let target = answer.headers["Location"] {
        client?.urlProtocol(
          self, wasRedirectedTo: URLRequest(url: URL(string: target)!), redirectResponse: response)
      }
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
      client?.urlProtocol(self, didLoad: answer.body)
      client?.urlProtocolDidFinishLoading(self)
    } catch {
      client?.urlProtocol(self, didFailWithError: error)
    }
  }
}

extension URLRequest {
  var path: String { URLComponents(url: url!, resolvingAgainstBaseURL: false)!.path }

  var query: [String: String] {
    let items = URLComponents(url: url!, resolvingAgainstBaseURL: false)!.queryItems ?? []
    return Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { $1 })
  }
}

func connection(
  _ type: FilesAccount.InstanceType = .paperlessAi, url: String = "https://archive.example",
  proxyHeaders: [String: String]? = nil, certificate: FilesAccount.Certificate? = nil
) -> FilesAccount.Connection {
  FilesAccount.Connection(
    url: url, apiKey: "secret", instanceType: type, proxyHeaders: proxyHeaders,
    clientCertificate: certificate)
}

func account(
  _ type: FilesAccount.InstanceType = .paperlessAi, rights: FilesAccount.Rights? = nil,
  pinned: [Int]? = nil
) -> FilesAccount {
  FilesAccount(
    id: "a1", name: "anna · archive.example", account: connection(type), rights: rights,
    pinned: pinned,
    texts: .init(
      allDocuments: "All documents", libraries: "Libraries", savedViews: "Saved views",
      correspondents: "Correspondents", documentTypes: "Document types", tags: "Tags",
      untitled: "Untitled"))
}

func browser(_ account: FilesAccount) throws -> ArchiveBrowser {
  ArchiveBrowser(
    account, api: try archiveAPI(for: account.account, configuration: StubInstance.configuration))
}
