import XCTest

@testable import ArchiveCore

final class EntryIdTests: XCTestCase {
  func testIdsSurviveTheRoundTrip() {
    for id in [
      "root", "all", "libraries", "library/3", "views", "view/4", "correspondents",
      "correspondent/5", "correspondent/5/2", "types", "type/6", "tags", "tag/7/2", "all/doc/42",
      "tag/7/2/doc/42", "view/4/doc/1",
    ] {
      XCTAssertEqual(EntryId(rawValue: id)?.rawValue, id)
    }
  }

  func testOtherIdsAreRefused() {
    for id in [
      "", "doc/42", "all/1", "library", "library/3/2", "tag/x", "tag/-1", "tag/7/", "tag/7/2/1",
      "tags/doc/1", "root/doc/1", "all/doc/", "all/doc/x", "all/doc/1/doc/2",
      "all/doc/99999999999999999999",
    ] {
      XCTAssertNil(EntryId(rawValue: id), id)
    }
  }

  func testAnEntryNamesItsParent() {
    XCTAssertEqual(EntryId(rawValue: "tag/7/2/doc/42")?.parent.rawValue, "tag/7/2")
    XCTAssertEqual(EntryId(rawValue: "tag/7/2")?.parent.rawValue, "tags")
    XCTAssertEqual(EntryId(rawValue: "tags")?.parent, .root)
  }
}
