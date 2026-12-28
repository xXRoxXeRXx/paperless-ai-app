import XCTest

@testable import ArchiveCore

final class FileNamesTests: XCTestCase {
  private func name(_ title: String, _ type: String = "application/pdf") -> String {
    FileNames.document(title, mimeType: type, untitled: "Untitled")
  }

  func testATitleBecomesAFileName() {
    XCTAssertEqual(name("Invoice 2024/05\\a\n b"), "Invoice 2024 05 a b.pdf")
    XCTAssertEqual(name("  "), "Untitled.pdf")
    XCTAssertEqual(name(".hidden"), "_hidden.pdf")
    XCTAssertLessThanOrEqual(name(String(repeating: "ü", count: 300)).utf8.count, 255)
  }

  func testTheExtensionFollowsTheType() {
    XCTAssertEqual(name("scan.PDF"), "scan.PDF")
    XCTAssertEqual(name("scan.png"), "scan.png.pdf")
    XCTAssertEqual(name("photo.jpeg", "image/jpeg"), "photo.jpeg")
    XCTAssertEqual(name("photo", "image/jpeg"), "photo.jpg")
    XCTAssertEqual(name("thing", "application/x-unknown"), "thing")
  }
}
