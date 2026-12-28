import XCTest

@testable import ArchiveCore

final class PaperlessNgxAPITests: XCTestCase {
  private func api() throws -> PaperlessNgxAPI {
    try PaperlessNgxAPI(connection(.paperlessNgx), configuration: StubInstance.configuration)
  }

  private func accepted() -> [String?] {
    StubInstance.requests.map { $0.value(forHTTPHeaderField: "Accept") }
  }

  func testAsksForTheNewestVersionTheInstanceOffers() async throws {
    let api = try self.api()
    StubInstance.answer { _ in
      .json(#"{"id":1,"title":"A","modified":"m"}"#, headers: ["X-Api-Version": "12"])
    }
    _ = try await api.document(1)
    _ = try await api.document(1)
    XCTAssertEqual(accepted(), ["application/json; version=9", "application/json; version=10"])
    XCTAssertEqual(
      StubInstance.requests.first?.value(forHTTPHeaderField: "Authorization"), "Token secret")
    XCTAssertEqual(StubInstance.requests.first?.url?.path(percentEncoded: true), "/api/documents/1/")
  }

  func testTriesTheOtherVersionWhenOneIsRefused() async throws {
    let api = try self.api()
    StubInstance.answer { request in
      request.value(forHTTPHeaderField: "Accept")?.hasSuffix("=9") == true
        ? .json("{}", status: 406) : .json(#"{"id":1,"title":"A"}"#)
    }
    _ = try await api.document(1)
    _ = try await api.document(1)
    XCTAssertEqual(accepted().map { $0?.suffix(2) }, ["=9", "10", "10"])
  }

  func testListsAreReadPageByPage() async throws {
    StubInstance.answer { request in
      request.query["page"] == "2"
        ? .json(#"{"results":[{"id":2,"title":"B"}],"next":null}"#)
        : .json(#"{"results":[{"id":1,"title":"A"}],"next":"http://internal/?page=2"}"#)
    }
    let api = try self.api()
    let query = api.query(for: FolderId(.tag, id: 7))
    let first = try await api.documents(query, cursor: nil, limit: 100)
    XCTAssertEqual(first.next, "2")
    let second = try await api.documents(query, cursor: first.next, limit: 100)
    XCTAssertEqual(second.rows.map(\.id), [2])
    XCTAssertNil(second.next)
    let sent = StubInstance.requests[1].query
    XCTAssertEqual(sent["tags__id__all"], "7")
    XCTAssertEqual(sent["ordering"], "-created")
    XCTAssertEqual(sent["page_size"], "100")
    XCTAssertEqual(StubInstance.requests[1].url?.host, "archive.example")
  }

  func testNamesTheUserMayNotSeeAreAnEmptyFolder() async throws {
    StubInstance.answer { _ in .json("{}", status: 403) }
    let tags = try await api().metadata(.tags)
    XCTAssertEqual(tags, [])
  }

  func testSavedViewRulesBecomeParameters() {
    let rules: [[String: Any]] = [
      ["rule_type": 6, "value": "1"], ["rule_type": 6, "value": "2"],
      ["rule_type": 20, "value": " tax "],
    ]
    XCTAssertEqual(
      PaperlessNgxSavedViews.parameters(rules, sortField: "added", reverse: true),
      ["tags__id__all": "1,2", "query": "tax", "ordering": "-added"])
    let unusable: [[[String: Any]]] = [
      [["rule_type": 7, "value": "true"]],
      [["rule_type": 6, "value": "x"]],
      [["rule_type": 3, "value": "1"], ["rule_type": 3, "value": "2"]],
      [["rule_type": 0, "value": NSNull()]],
    ]
    for rules in unusable {
      XCTAssertNil(PaperlessNgxSavedViews.parameters(rules, sortField: nil, reverse: false))
    }
  }
}
