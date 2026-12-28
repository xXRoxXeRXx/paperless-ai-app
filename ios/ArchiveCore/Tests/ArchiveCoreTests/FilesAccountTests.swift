import XCTest

@testable import ArchiveCore

final class FilesAccountTests: XCTestCase {
  /// The same text as in test/features/file_locations/file_locations_test.dart.
  func testReadsWhatTheAppPublishes() throws {
    let json = """
      [{"id":"a1","name":"anna · archive.example","account":{"id":"a1","url":"https://archive.example",\
      "apiKey":"secret","instanceType":"paperlessNgx","keyOrigin":"signIn",\
      "proxyHeaders":{"CF-Access-Client-Id":"x"},"username":"anna"},\
      "rights":{"hasLibraries":true,"libraries":[{"id":3,"name":"Home"}],"readsSavedViews":true,"uploads":true,\
      "edits":true,"deletes":false,"storesVersions":true,"writableLibraries":[3],\
      "uploadLibrary":null},\
      "pinned":[42],"texts":{"allDocuments":"All","libraries":"Libraries","savedViews":"Views",\
      "correspondents":"Correspondents","documentTypes":"Types","tags":"Tags","untitled":"Untitled"}},\
      {"id":"a2","name":"ben","account":{"id":"a2","url":"https://b.example","apiKey":"k",\
      "instanceType":"paperlessAi"},"rights":null,"pinned":null,"texts":{"allDocuments":"All",\
      "libraries":"Libraries","savedViews":"Views","correspondents":"Correspondents",\
      "documentTypes":"Types","tags":"Tags","untitled":"Untitled"}}]
      """
    let accounts = try JSONDecoder().decode([FilesAccount].self, from: Data(json.utf8))
    XCTAssertEqual(accounts[0].account.instanceType, .paperlessNgx)
    XCTAssertEqual(accounts[0].account.proxyHeaders, ["CF-Access-Client-Id": "x"])
    XCTAssertEqual(accounts[0].rights?.libraries, [.init(id: 3, name: "Home")])
    XCTAssertEqual(accounts[0].pinned, [42])
    XCTAssertNil(accounts[1].rights)
    XCTAssertNil(accounts[1].pinned)
  }

  func testWhatTheAppDoesNotKnowStaysAsItWas() {
    let rights = FilesAccount.Rights(hasLibraries: true, libraries: [], readsSavedViews: true)
    let earlier = account(rights: rights, pinned: [1])
    XCTAssertEqual(account().keeping(earlier), earlier)
    XCTAssertEqual(account(pinned: []).keeping(earlier).pinned, [])
    XCTAssertNil(account().keeping(nil).rights)
  }
}

final class ClientIdentityTests: XCTestCase {
  /// The certificates of the Dart tests (test/support/tls).
  private func certificate(_ name: String, password: String = "test") throws
    -> FilesAccount.Certificate
  {
    var root = URL(fileURLWithPath: #filePath)
    for _ in 0..<5 { root.deleteLastPathComponent() }
    let file = root.appendingPathComponent("test/support/tls/\(name)")
    return .init(pkcs12: try Data(contentsOf: file).base64EncodedString(), password: password)
  }

  func testReadsTheCertificatesTheAppAccepts() throws {
    XCTAssertNotNil(ClientIdentity.credential(try certificate("client.p12"))?.identity)
  }

  func testAnUnreadableOneIsNone() throws {
    XCTAssertNil(ClientIdentity.credential(try certificate("client.p12", password: "wrong")))
    XCTAssertNil(ClientIdentity.credential(try certificate("client-nokey.p12")))
    XCTAssertNil(ClientIdentity.credential(.init(pkcs12: "no base64", password: "test")))
  }
}
