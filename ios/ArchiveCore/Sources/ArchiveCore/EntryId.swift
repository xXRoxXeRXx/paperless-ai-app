import Foundation

/// A folder of an Account's location: `<kind>`, `<kind>/<id>`, or
/// `<kind>/<id>/<library id>` for metadata of one Library. The same ids as
/// `ArchiveEntryId` in Dart; the system keeps them, so their form never
/// changes.
struct FolderId: Hashable {
  enum Kind: String, CaseIterable {
    case root
    case allDocuments = "all"
    case libraries
    case library
    case savedViews = "views"
    case savedView = "view"
    case correspondents
    case correspondent
    case documentTypes = "types"
    case documentType = "type"
    case tags
    case tag

    /// The folder that lists the folders of this kind; nil for a fixed one.
    var list: Kind? {
      switch self {
      case .library: return .libraries
      case .savedView: return .savedViews
      case .correspondent: return .correspondents
      case .documentType: return .documentTypes
      case .tag: return .tags
      default: return nil
      }
    }

    /// Whether ids of this kind are only unique within one Library.
    var isInLibrary: Bool {
      self == .correspondent || self == .documentType || self == .tag
    }
  }

  let kind: Kind
  let id: Int?
  let libraryId: Int?

  init(_ kind: Kind, id: Int? = nil, libraryId: Int? = nil) {
    self.kind = kind
    self.id = id
    self.libraryId = libraryId
  }

  static let root = FolderId(.root)
  static let allDocuments = FolderId(.allDocuments)

  init?(rawValue: String) {
    let parts = rawValue.split(separator: "/", omittingEmptySubsequences: false)
    guard let first = parts.first, let kind = Kind(rawValue: String(first)) else { return nil }
    guard kind.list != nil else {
      guard parts.count == 1 else { return nil }
      self.init(kind)
      return
    }
    guard parts.count == 2 || (parts.count == 3 && kind.isInLibrary) else { return nil }
    let ids = parts.dropFirst().map(EntryId.number)
    guard let id = ids[0] else { return nil }
    if ids.count == 2, ids[1] == nil { return nil }
    self.init(kind, id: id, libraryId: ids.count == 2 ? ids[1] : nil)
  }

  var rawValue: String {
    ([kind.rawValue] + [id, libraryId].compactMap { $0.map(String.init) })
      .joined(separator: "/")
  }

  /// Whether the folder lists Documents rather than folders.
  var holdsDocuments: Bool { kind == .allDocuments || kind.list != nil }

  var parent: FolderId { FolderId(kind.list ?? .root) }
}

/// An item of an Account's location. An item has exactly one parent there,
/// so a Document's id names the folder it is seen in: `all/doc/42`,
/// `tag/7/2/doc/42`.
enum EntryId: Hashable {
  case folder(FolderId)
  case document(Int, in: FolderId)

  init?(rawValue: String) {
    guard let mark = rawValue.range(of: "/doc/") else {
      guard let folder = FolderId(rawValue: rawValue) else { return nil }
      self = .folder(folder)
      return
    }
    guard
      let folder = FolderId(rawValue: String(rawValue[..<mark.lowerBound])),
      folder.holdsDocuments,
      let id = Self.number(rawValue[mark.upperBound...])
    else { return nil }
    self = .document(id, in: folder)
  }

  var rawValue: String {
    switch self {
    case .folder(let folder): return folder.rawValue
    case .document(let id, let folder): return "\(folder.rawValue)/doc/\(id)"
    }
  }

  var parent: FolderId {
    switch self {
    case .folder(let folder): return folder.parent
    case .document(_, let folder): return folder
    }
  }

  static func number(_ text: Substring) -> Int? {
    guard (1...15).contains(text.count), text.allSatisfy({ $0.isASCII && $0.isNumber })
    else { return nil }
    return Int(text)
  }
}
