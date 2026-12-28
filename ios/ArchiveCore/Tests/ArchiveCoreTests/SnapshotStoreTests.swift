import XCTest

@testable import ArchiveCore

final class SnapshotStoreTests: XCTestCase {
  private var documents: [Int: String] = [:]
  private var file: URL!

  override func setUp() {
    documents = [1: "Bill", 2: "Letter"]
    file = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString).appendingPathComponent("a1.json")
    StubInstance.answer { [unowned self] request in
      func row(_ id: Int, _ title: String) -> String {
        #"{"id":\#(id),"title":"\#(title)","mime_type":"application/pdf","modified":"\#(title)"}"#
      }
      if let id = Int(request.url!.lastPathComponent) {
        return documents[id].map { .json(row(id, $0)) } ?? .json("{}", status: 404)
      }
      let rows = documents.sorted { $0.key < $1.key }.map { row($0.key, $0.value) }
      return .json(#"{"results":[\#(rows.joined(separator: ","))],"nextCursor":null}"#)
    }
  }

  override func tearDown() {
    try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
  }

  private func list(_ store: SnapshotStore, _ archive: ArchiveBrowser) async throws {
    let entries = try await archive.page(of: .allDocuments).entries
    await store.listed(
      .allDocuments,
      versions: Dictionary(uniqueKeysWithValues: entries.map { ($0.id.rawValue, $0.version) }))
  }

  private func currentAnchor(_ store: SnapshotStore) async throws -> String {
    let anchor = await store.anchor
    return try XCTUnwrap(anchor)
  }

  func testAFolderThatCannotBeListedKeepsNoOtherBack() async throws {
    let archive = try browser(account())
    let store = SnapshotStore(file: nil)
    try await list(store, archive)
    let tag = FolderId(.tag, id: 7)
    await store.listed(tag, versions: ["tag/7/doc/1": "v"])
    let anchor = try await currentAnchor(store)
    StubInstance.answer { request in
      request.query["tags"] == nil
        ? .json(#"{"results":[],"nextCursor":null}"#) : .json("{}", status: 403)
    }
    let changes = try await store.changes(since: anchor, archive)
    XCTAssertEqual(changes?.deleted.map(\.rawValue), ["all/doc/1", "all/doc/2"])
  }

  func testAPageThatIsGoneIsNoFolderThatIsGone() async throws {
    let archive = try browser(account())
    let store = SnapshotStore(file: nil)
    try await list(store, archive)
    let anchor = try await currentAnchor(store)
    StubInstance.answer { request in
      request.query["cursor"] == nil
        ? .json(#"{"results":[],"nextCursor":"2"}"#) : .json("{}", status: 404)
    }
    let changes = try await store.changes(since: anchor, archive)
    XCTAssertEqual(changes?.deleted, [])
    XCTAssertEqual(changes?.anchor, anchor)
  }

  func testTellsWhatChangedInAListedFolder() async throws {
    let archive = try browser(account())
    let store = SnapshotStore(file: file)
    try await list(store, archive)
    let anchor = try await currentAnchor(store)

    let none = try await store.changes(since: anchor, archive)
    XCTAssertEqual(none?.updated.count, 0)
    XCTAssertEqual(none?.deleted, [])
    XCTAssertEqual(none?.anchor, anchor)

    documents = [1: "Bill paid", 3: "New"]
    // Another process of the extension goes on where the last one was.
    let next = SnapshotStore(file: file)
    let found = try await next.changes(since: anchor, archive)
    let changes = try XCTUnwrap(found)
    XCTAssertEqual(changes.updated.map(\.name), ["Bill paid.pdf", "New.pdf"])
    XCTAssertEqual(changes.deleted.map(\.rawValue), ["all/doc/2"])
    XCTAssertNotEqual(changes.anchor, anchor)

    // The answer did not arrive: the same changes are told again.
    let again = try await next.changes(since: anchor, archive)
    XCTAssertEqual(again?.updated.map(\.name), ["Bill paid.pdf", "New.pdf"])
    XCTAssertEqual(again?.deleted.map(\.rawValue), ["all/doc/2"])
    XCTAssertEqual(again?.anchor, changes.anchor)
    let after = try await next.changes(since: changes.anchor, archive)
    XCTAssertEqual(after?.updated.count, 0)

    documents[4] = "Newer"
    _ = try await next.changes(since: changes.anchor, archive)
    let stale = try await next.changes(since: anchor, archive)
    XCTAssertNil(stale)
  }

  func testAFailedTryLosesNoChange() async throws {
    let archive = try browser(account())
    let store = SnapshotStore(file: nil)
    try await list(store, archive)
    let anchor = try await currentAnchor(store)
    StubInstance.answer { _ in throw URLError(.notConnectedToInternet) }
    do {
      _ = try await store.changes(since: anchor, archive)
      XCTFail("no error")
    } catch {
      XCTAssertEqual(error as? ArchiveError, .unreachable)
    }
    let unchanged = await store.anchor
    XCTAssertEqual(unchanged, anchor)
  }

  func testPinnedDocumentsAreToldWithoutAnyFolder() async throws {
    let store = SnapshotStore(file: nil)
    let anchor = try await currentAnchor(store)
    // Document 9 is gone, and no reason to fail.
    let pinned = try await store.changes(since: anchor, browser(account(pinned: [2, 9])))
    XCTAssertEqual(pinned?.updated.map(\.id.rawValue), ["all/doc/2"])
    XCTAssertEqual(account(pinned: [2]).pinnedItems, ["all/doc/2"])
  }

  func testOnlyFoldersTheSystemKeepsAreListedAgain() async throws {
    let archive = try browser(account())
    let store = SnapshotStore(file: nil)
    try await list(store, archive)
    await store.materialized([.root])
    let known = await store.knownFolders
    XCTAssertEqual(known, [.root])
    // One missing here is told as a whole.
    await store.materialized([.allDocuments])
    let changes = try await store.changes(since: currentAnchor(store), archive)
    XCTAssertEqual(changes?.updated.count, 2)
  }
}

extension SnapshotStoreTests {
  func testEqualNamesInAFolderAreToldApart() async throws {
    func entry(_ id: Int, _ name: String) -> ArchiveEntry {
      ArchiveEntry(id: .document(id, in: .allDocuments), name: name, mimeType: "application/pdf")
    }
    let store = SnapshotStore(file: nil)
    let first = await store.unique([entry(1, "Bill.pdf"), entry(2, "bill.pdf")], in: .allDocuments)
    XCTAssertEqual(first.map(\.name), ["Bill.pdf", "bill (2).pdf"])
    // Whatever the order, and one by one, the names stay.
    let second = await store.unique([entry(3, "Bill.pdf"), entry(2, "bill.pdf")], in: .allDocuments)
    XCTAssertEqual(second.map(\.name), ["Bill (3).pdf", "bill (2).pdf"])
    let elsewhere = await store.unique([entry(2, "bill.pdf")], in: FolderId(.tag, id: 7))
    XCTAssertEqual(elsewhere.map(\.name), ["bill.pdf"])
    // A name is free again once its entry has gone or has another one.
    _ = await store.unique([entry(1, "Letter.pdf")], in: .allDocuments)
    let third = await store.unique([entry(2, "bill.pdf")], in: .allDocuments)
    XCTAssertEqual(third.map(\.name), ["bill.pdf"])
  }
}
