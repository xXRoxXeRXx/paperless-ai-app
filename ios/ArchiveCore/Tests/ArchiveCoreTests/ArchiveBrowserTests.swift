import XCTest

@testable import ArchiveCore

final class ArchiveBrowserTests: XCTestCase {
  func testTheRootFollowsTheRights() async throws {
    let few = try await browser(account()).page(of: .root).entries
    XCTAssertEqual(few.map(\.id.rawValue), ["all", "correspondents", "types", "tags"])
    let rights = FilesAccount.Rights(
      hasLibraries: true, libraries: [.init(id: 3, name: "Home")], readsSavedViews: true)
    let archive = try browser(account(rights: rights))
    let all = try await archive.page(of: .root).entries
    XCTAssertEqual(
      all.map(\.id.rawValue), ["all", "libraries", "views", "correspondents", "types", "tags"])
    XCTAssertEqual(all[0].name, "All documents")
    let libraries = try await archive.page(of: FolderId(.libraries)).entries
    XCTAssertEqual(libraries.map(\.id.rawValue), ["library/3"])
  }

  func testDocumentsAreFilesOfTheFolderTheyAreIn() async throws {
    StubInstance.answer { _ in
      .json(
        """
        {"results":[{"id":42,"title":"Bill","created":"2024-05-06","mime_type":"application/pdf",
        "modified":"2024-06-01T10:00:00.123456Z"}],"nextCursor":"next"}
        """)
    }
    let archive = try browser(account(pinned: [42]))
    let page = try await archive.page(of: FolderId(.tag, id: 7, libraryId: 2), cursor: "c+1")
    XCTAssertEqual(page.next, "next")
    let entry = try XCTUnwrap(page.entries.first)
    XCTAssertEqual(entry.id.rawValue, "tag/7/2/doc/42")
    XCTAssertEqual(entry.name, "Bill.pdf")
    XCTAssertEqual(entry.contentVersion, "2024-06-01T10:00:00.123456Z")
    XCTAssertFalse(entry.isPinned)
    XCTAssertEqual(
      StubInstance.requests.first?.query,
      ["sort": "-created", "tags": "7", "library": "2", "cursor": "c+1", "limit": "100"])
    XCTAssertEqual(
      StubInstance.requests.first?.value(forHTTPHeaderField: "x-api-key"), "secret")

    // Kept on the device once, not in every folder.
    let all = try await archive.page(of: .allDocuments).entries
    XCTAssertEqual(all.map(\.isPinned), [true])
    XCTAssertNotEqual(all[0].metadataVersion, entry.metadataVersion)
  }

  func testDates() {
    let day = DocumentRow.date("2024-05-06")
    XCTAssertEqual(day.map { Calendar.current.component(.day, from: $0) }, 6)
    XCTAssertEqual(DocumentRow.date("1970-01-01T00:00:10.5Z")?.timeIntervalSince1970, 10)
    XCTAssertEqual(DocumentRow.date("1970-01-01T02:00:00+02:00")?.timeIntervalSince1970, 0)
    XCTAssertNil(DocumentRow.date("soon"))
    XCTAssertNil(DocumentRow.date(nil))
  }

  func testTheSameNameInTwoLibrariesIsToldApart() async throws {
    StubInstance.answer { _ in
      .json(
        """
        {"tags":[{"id":1,"name":"Tax","library_id":3},{"id":1,"name":"Tax","library_id":4},
        {"id":2,"name":"Car","library_id":3}]}
        """)
    }
    let rights = FilesAccount.Rights(
      hasLibraries: true, libraries: [.init(id: 3, name: "Home"), .init(id: 4, name: "Work")],
      readsSavedViews: false)
    let tags = try await browser(account(rights: rights)).page(of: FolderId(.tags)).entries
    XCTAssertEqual(tags.map(\.name), ["Tax (Home)", "Tax (Work)", "Car"])
    XCTAssertEqual(tags.map(\.id.rawValue), ["tag/1/3", "tag/1/4", "tag/2/3"])
  }

  func testASavedViewIsOpenedWithItsFilterOrLeftOut() async throws {
    StubInstance.answer { request in
      request.path == "/api/saved-views"
        ? .json(
          """
          [{"id":1,"name":" Tax ","filter":{"tags":"7","year":2024,"inbox":true,"cursor":"x",
          "limit":5,"q":null}},{"id":2,"name":"Odd","filter":{"tags":[1]}}]
          """) : .json(#"{"results":[],"nextCursor":null}"#)
    }
    let archive = try browser(account())
    let views = try await archive.page(of: FolderId(.savedViews)).entries
    XCTAssertEqual(views.map(\.name), ["Tax"])
    _ = try await archive.page(of: FolderId(.savedView, id: 1))
    XCTAssertEqual(
      StubInstance.requests.last?.query,
      ["tags": "7", "year": "2024", "inbox": "true", "limit": "100"])
    do {
      _ = try await archive.page(of: FolderId(.savedView, id: 2))
      XCTFail("opened")
    } catch {
      XCTAssertEqual(error as? ArchiveError, .notFound)
    }
  }

  func testAPdfIsTheArchivedOneAndOthersTheOriginal() async throws {
    let archive = try browser(account())
    for (type, original) in [("application/pdf", nil), ("image/png", "true"), ("text/html", "true")] {
      StubInstance.answer { _ in .file("x", type: type) }
      let entry = ArchiveEntry(id: .document(1, in: .allDocuments), name: "x", mimeType: type)
      let file = try await archive.download(entry, into: FileManager.default.temporaryDirectory)
      try FileManager.default.removeItem(at: file)
      XCTAssertEqual(StubInstance.requests.first?.query["original"], original)
    }
  }
}
