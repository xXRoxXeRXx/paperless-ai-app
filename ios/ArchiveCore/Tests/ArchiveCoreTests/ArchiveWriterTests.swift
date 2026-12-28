import XCTest

@testable import ArchiveCore

final class ArchiveWriterTests: XCTestCase {
  private var file: URL!
  private var sha256 = ""

  private let rights = FilesAccount.Rights(
    hasLibraries: true, libraries: [.init(id: 3, name: "Home"), .init(id: 4, name: "Work")],
    uploads: true, edits: true, deletes: true, storesVersions: true, writableLibraries: [3],
    uploadLibrary: 3)
  private let shown = EntryId.document(42, in: .allDocuments)
  private let ngxRights = FilesAccount.Rights(
    uploads: true, edits: true, deletes: true, storesVersions: true)

  override func setUpWithError() throws {
    file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try Data("hello".utf8).write(to: file)
    sha256 = try ArchiveWriter.checksums(of: file).sha256
  }

  override func tearDown() { try? FileManager.default.removeItem(at: file) }

  private func writer(
    _ type: FilesAccount.InstanceType = .paperlessAi, log: WriteLog = WriteLog(file: nil),
    rights: FilesAccount.Rights? = nil
  ) throws -> ArchiveWriter {
    let own = type == .paperlessAi ? self.rights : ngxRights
    return ArchiveWriter(
      browser: try browser(account(type, rights: rights ?? own)), log: log,
      directory: FileManager.default.temporaryDirectory, wait: {}, checks: 3)
  }

  private func sent(_ method: String) -> [URLRequest] {
    StubInstance.requests.filter { $0.httpMethod == method }
  }

  private func failure(_ work: () async throws -> Void) async -> ArchiveError? {
    do {
      try await work()
      return nil
    } catch {
      return error as? ArchiveError
    }
  }

  private func document(_ json: String = #""library_id":3"#) -> StubInstance.Answer {
    .json(
      #"{"id":42,"title":"Bill","mime_type":"application/pdf","modified":"m",\#(json)}"#)
  }

  func testChecksums() throws {
    let sums = try ArchiveWriter.checksums(of: file)
    XCTAssertEqual(
      sums.sha256, "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824")
    XCTAssertEqual(sums.md5, "5d41402abc4b2a76b9719d911017c592")
  }

  // MARK: Paperless-AI

  func testAFileIsAddedOnceHoweverOftenItIsTried() async throws {
    StubInstance.answer { [unowned self] request in
      request.httpMethod == "POST"
        ? .json(#"{"results":[{"status":"stored","documentId":42}]}"#) : document()
    }
    let writer = try self.writer()
    let entry = try await writer.add(file, name: "Bill.pdf", to: .allDocuments, item: "t1")
    XCTAssertEqual(entry?.id.rawValue, "all/doc/42")
    XCTAssertEqual(entry?.canWrite, true)
    let library = try await writer.add(
      file, name: "Bill.pdf", to: FolderId(.library, id: 3), item: "t1")
    XCTAssertEqual(library?.id.rawValue, "library/3/doc/42")
    let keys = sent("POST").map { $0.value(forHTTPHeaderField: "Idempotency-Key") }
    XCTAssertEqual(keys.count, 2)
    XCTAssertNotNil(keys[0])
    XCTAssertEqual(keys[0], keys[1])
  }

  func testAFileInATagIsShownInAllDocuments() async throws {
    StubInstance.answer { [unowned self] request in
      request.httpMethod == "POST"
        ? .json(#"{"results":[{"status":"duplicate","documentId":42}]}"#) : document()
    }
    let entry = try await writer().add(
      file, name: "Bill.pdf", to: FolderId(.tag, id: 7, libraryId: 3), item: "t1")
    XCTAssertEqual(entry?.id.rawValue, "all/doc/42")
  }

  func testAFileThatMayNotBeAddedIsNotSent() async throws {
    StubInstance.answer { _ in .json("{}") }
    let other = await failure {
      _ = try await writer().add(file, name: "a", to: FolderId(.library, id: 4), item: "t")
    }
    XCTAssertEqual(other, .forbidden)
    let none = await failure {
      _ = try await writer(rights: .init()).add(file, name: "a", to: .allDocuments, item: "t")
    }
    XCTAssertEqual(none, .forbidden)
    XCTAssertTrue(StubInstance.requests.isEmpty)
    StubInstance.answer { _ in .json(#"{"results":[{"status":"rejected","error":"no"}]}"#) }
    let refused = await failure {
      _ = try await writer().add(file, name: "a.exe", to: .allDocuments, item: "t")
    }
    XCTAssertEqual(refused, .fileRefused)
  }

  func testAChangedFileIsANewVersion() async throws {
    var version = 1
    StubInstance.answer { [unowned self] request in
      if request.httpMethod == "POST" {
        version += 1
        return .json(#"{"results":[{"status":"stored","documentId":42}]}"#)
      }
      return document(#""library_id":3,"current_version":\#(version)"#)
    }
    let log = WriteLog(file: nil)
    await log.setRevision("1", of: shown)
    let writer = try self.writer(log: log)
    let entry = try await writer.browser.entry(.document(42, in: .allDocuments))
    let stored = try await writer.replace(entry, with: file)
    XCTAssertTrue(stored)
    XCTAssertEqual(sent("POST").map(\.path), ["/api/documents/42/versions"])
    let revision = await log.revision(of: shown)
    XCTAssertEqual(revision, "2")
  }

  func testAChangeOfAnOldFileIsKeptAsANewDocument() async throws {
    StubInstance.answer { [unowned self] request in
      request.httpMethod == "POST"
        ? .json(#"{"results":[{"status":"stored","documentId":43}]}"#)
        : document(#""library_id":3,"current_version":5"#)
    }
    let log = WriteLog(file: nil)
    await log.setRevision("1", of: shown)
    let writer = try self.writer(log: log)
    let entry = try await writer.browser.entry(.document(42, in: .allDocuments))
    let stored = try await writer.replace(entry, with: file)
    XCTAssertFalse(stored)
    XCTAssertEqual(sent("POST").map(\.path), ["/api/documents/upload"])
  }

  /// The system keeps a file for each folder a Document is shown in.
  func testAFileOfAnUnknownRevisionOverwritesNothing() async throws {
    StubInstance.answer { [unowned self] request in
      request.httpMethod == "POST"
        ? .json(#"{"results":[{"status":"stored","documentId":43}]}"#)
        : document(#""library_id":3,"current_version":5"#)
    }
    let log = WriteLog(file: nil)
    await log.setRevision("5", of: .document(42, in: FolderId(.tag, id: 7)))
    let writer = try self.writer(log: log)
    let entry = try await writer.browser.entry(shown)
    let stored = try await writer.replace(entry, with: file)
    XCTAssertFalse(stored)
    XCTAssertEqual(sent("POST").map(\.path), ["/api/documents/upload"])
  }

  func testAChangeIsKeptWhenTheDocumentTakesNoNewFile() async throws {
    for status in [400, 403, 404, 409] {
      StubInstance.answer { [unowned self] request in
        if request.path.hasSuffix("/versions") { return .json("{}", status: status) }
        return request.httpMethod == "POST"
          ? .json(#"{"results":[{"status":"stored","documentId":43}]}"#)
          : document(#""library_id":3,"current_version":1"#)
      }
      let log = WriteLog(file: nil)
      await log.setRevision("1", of: shown)
      let writer = try self.writer(log: log)
      let entry = try await writer.browser.entry(shown)
      let stored = try await writer.replace(entry, with: file)
      XCTAssertFalse(stored, "\(status)")
      XCTAssertEqual(
        sent("POST").map(\.path), ["/api/documents/42/versions", "/api/documents/upload"])
    }
  }

  func testAVersionOfSomeoneElseIsNotTakenForOurs() async throws {
    var version = 1
    StubInstance.answer { [unowned self] request in
      if request.path.hasSuffix("/lookup") { return .json("{}") }
      if request.path.hasSuffix("/versions") {
        version += 1
        throw URLError(.timedOut)
      }
      return request.httpMethod == "POST"
        ? .json(#"{"results":[{"status":"stored","documentId":43}]}"#)
        : document(#""library_id":3,"current_version":\#(version)"#)
    }
    let log = WriteLog(file: nil)
    await log.setRevision("1", of: shown)
    let writer = try self.writer(log: log)
    let entry = try await writer.browser.entry(shown)
    let lost = await failure { _ = try await writer.replace(entry, with: file) }
    XCTAssertEqual(lost, .unreachable)
    let stored = try await writer.replace(entry, with: file)
    XCTAssertFalse(stored)
    XCTAssertEqual(sent("POST").last?.path, "/api/documents/upload")
  }

  func testAVersionWhoseAnswerWasLostIsNotStoredTwice() async throws {
    var version = 1
    let ours = sha256
    StubInstance.answer { [unowned self] request in
      if request.path.hasSuffix("/lookup") { return .json(#"{"\#(ours)":42}"#) }
      if request.httpMethod == "POST" {
        version += 1
        throw URLError(.timedOut)
      }
      return document(#""library_id":3,"current_version":\#(version)"#)
    }
    let log = WriteLog(file: nil)
    await log.setRevision("1", of: shown)
    let writer = try self.writer(log: log)
    let entry = try await writer.browser.entry(.document(42, in: .allDocuments))
    let lost = await failure { _ = try await writer.replace(entry, with: file) }
    XCTAssertEqual(lost, .unreachable)
    let stored = try await writer.replace(entry, with: file)
    XCTAssertTrue(stored)
    XCTAssertEqual(sent("POST").filter { $0.path.hasSuffix("/versions") }.count, 1)
  }

  func testRenamingChangesTheTitle() async throws {
    StubInstance.answer { [unowned self] _ in document() }
    let writer = try self.writer()
    let entry = try await writer.browser.entry(.document(42, in: .allDocuments))
    try await writer.rename(entry, to: "Bill.pdf")
    XCTAssertEqual(sent("PATCH").count, 0)
    try await writer.rename(entry, to: "Invoice 2.pdf")
    XCTAssertEqual(sent("PATCH").map(\.path), ["/api/documents/42"])
  }

  func testTitles() {
    func title(_ name: String, shown: String) -> String? {
      FileNames.title(name, id: 42, shown: shown, title: "Bill", mimeType: "application/pdf")
    }
    XCTAssertEqual(title("Bill 2024.pdf", shown: "Bill.pdf"), "Bill 2024")
    XCTAssertEqual(title("Bill.txt", shown: "Bill.pdf"), "Bill.txt")
    XCTAssertNil(title("Bill (42).pdf", shown: "Bill (42).pdf"))
    XCTAssertNil(title("Bill 2.pdf", shown: "Bill (42).pdf"))
    XCTAssertEqual(title("Letter (42).pdf", shown: "Bill (42).pdf"), "Letter")
    XCTAssertNil(title(".pdf", shown: ".pdf"))
  }

  func testADocumentThatIsGoneIsDeleted() async throws {
    StubInstance.answer { _ in .json("{}", status: 404) }
    try await writer().delete(42)
    StubInstance.answer { _ in .json("{}", status: 403) }
    let refused = await failure { try await writer().delete(42) }
    XCTAssertEqual(refused, .forbidden)
  }

  // MARK: Paperless-ngx

  func testATaskIsFollowedAndNotStartedTwice() async throws {
    var task = "STARTED"
    StubInstance.answer { [unowned self] request in
      switch request.path {
      case "/api/documents/post_document", "/api/documents/post_document/": return .json(#""uuid""#)
      case "/api/tasks", "/api/tasks/":
        return .json(#"[{"status":"\#(task)","related_document":"42"}]"#)
      case "/api/documents", "/api/documents/": return .json(#"{"results":[],"next":null}"#)
      default: return document(#""user_can_change":true"#)
      }
    }
    let writer = try self.writer(.paperlessNgx)
    let slow = await failure {
      _ = try await writer.add(file, name: "a.pdf", to: .allDocuments, item: "t")
    }
    XCTAssertEqual(slow, .unreachable)
    task = "SUCCESS"
    let entry = try await writer.add(file, name: "a.pdf", to: .allDocuments, item: "t")
    XCTAssertEqual(entry?.id.rawValue, "all/doc/42")
    XCTAssertEqual(sent("POST").count, 1)
  }

  func testATaskTheInstanceDoesNotShowIsGivenUp() async throws {
    var tasks = StubInstance.Answer.json("[]")
    for hidden in [tasks, .json("{}", status: 403)] {
      tasks = hidden
      StubInstance.answer { request in
        switch request.path {
        case "/api/documents/post_document/": return .json(#""uuid""#)
        case "/api/tasks/": return tasks
        default: return .json(#"{"results":[],"next":null}"#)
        }
      }
      let writer = try self.writer(.paperlessNgx)
      for sentSoFar in 1...2 {
        let error = await failure {
          _ = try await writer.add(file, name: "a.pdf", to: .allDocuments, item: "t")
        }
        XCTAssertEqual(error, .unreachable)
        XCTAssertEqual(sent("POST").count, sentSoFar)
      }
    }
  }

  func testAFileTheArchiveHasIsNotSent() async throws {
    let wanted = sha256
    StubInstance.answer { [unowned self] request in
      request.query["checksum__iexact"] == wanted
        ? .json(#"{"results":[{"id":42}],"next":null}"#) : document(#""user_can_change":true"#)
    }
    let entry = try await writer(.paperlessNgx).add(
      file, name: "a.pdf", to: .allDocuments, item: "t")
    XCTAssertEqual(entry?.id.rawValue, "all/doc/42")
    XCTAssertEqual(sent("POST").count, 0)
  }

  func testTaskStates() {
    let states: [(String, TaskState)] = [
      (#"{"status":"PENDING"}"#, .running),
      (#"{"status":"success","related_document_ids":[7]}"#, .stored(7)),
      (#"{"status":"FAILURE","result":"It is a duplicate of Bill (#7)"}"#, .duplicate(7)),
      (#"{"status":"failure","result_data":{"duplicate_of":7}}"#, .duplicate(7)),
      (#"{"status":"FAILURE","result":"broken"}"#, .failed),
      (#"{"status":"REVOKED"}"#, .failed),
    ]
    for (json, state) in states {
      let task = try? JSONSerialization.jsonObject(with: Data(json.utf8))
      XCTAssertEqual(PaperlessNgxAPI.state(task as Any), state, json)
    }
  }

  func testAForeignDocumentCanOnlyBeRead() async throws {
    StubInstance.answer { [unowned self] _ in document(#""user_can_change":false"#) }
    let entry = try await writer(.paperlessNgx).browser.entry(.document(42, in: .allDocuments))
    XCTAssertFalse(entry.canWrite || entry.canRename || entry.canDelete)
  }

  // MARK: Leftovers

  func testAFileThatCannotBeReadIsNotReplaced() throws {
    let place = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: place) }
    // A directory exists, but cannot be read as a file.
    try FileManager.default.createDirectory(at: place, withIntermediateDirectories: false)
    let contents = StoredContents(file: place, empty: [String]())
    XCTAssertFalse(contents.isReadable)
    contents.value = ["lost"]
    XCTAssertEqual(contents.value, [])
    try FileManager.default.removeItem(at: place)
    JSONFile.write(["kept"], to: place)
    XCTAssertEqual(contents.value, ["kept"])
    // One that is missing is made.
    try FileManager.default.removeItem(at: place)
    let new = StoredContents(file: place, empty: [String]())
    new.value = ["new"]
    XCTAssertEqual(try JSONFile.read(place), ["new"])
  }

  func testChangesForTheAppAreTakenOnce() {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let change = ArchiveChange(documentId: 42, kind: .deleted)
    change.leave(in: directory)
    XCTAssertEqual(ArchiveChange.take(from: directory), [change])
    XCTAssertEqual(ArchiveChange.take(from: directory), [])
  }
}
