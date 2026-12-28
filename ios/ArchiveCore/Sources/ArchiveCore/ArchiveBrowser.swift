import CryptoKit
import Foundation

/// One item as the Files app shows it.
struct ArchiveEntry: Equatable {
  let id: EntryId
  var name: String
  /// Nil for a folder.
  var mimeType: String?
  var date: Date?
  /// The version of the file; changes with every change of the Document.
  var contentVersion = "1"
  /// Kept on the device by the system.
  var isPinned = false
  var canWrite = false
  var canRename = false
  var canDelete = false
  /// The Library of a Document.
  var libraryId: Int?

  /// Changes with everything else the Files app shows.
  var metadataVersion: String {
    let shown = "\(name)|\(mimeType ?? "")|\(date?.timeIntervalSince1970 ?? 0)|\(isPinned)"
      + "|\(canWrite)|\(canRename)|\(canDelete)"
    return SHA256.hash(data: Data(shown.utf8)).prefix(12)
      .map { String(format: "%02x", $0) }.joined()
  }

  var version: String { "\(contentVersion)|\(metadataVersion)" }
}

struct EntryPage {
  let entries: [ArchiveEntry]
  let next: String?
}

/// The archive of one Account as the Files app shows it: the folders of
/// Android's file picker (archive_browser.dart), read live.
final class ArchiveBrowser {
  static let pageSize = 100
  static let pdf = "application/pdf"

  let account: FilesAccount
  let api: ArchiveAPI
  private let pinned: Set<Int>
  private let names: SnapshotStore

  /// `names` keeps the names in a folder apart.
  init(_ account: FilesAccount, api: ArchiveAPI, names: SnapshotStore = SnapshotStore(file: nil)) {
    self.account = account
    self.api = api
    self.names = names
    pinned = Set(account.pinned ?? [])
  }

  /// One page of `folder`.
  func page(of folder: FolderId, cursor: String? = nil) async throws -> EntryPage {
    let page: EntryPage
    do {
      page = try await read(folder, cursor: cursor)
    } catch ArchiveError.notFound where cursor != nil {
      // The folder was there for the page before: only this page is gone.
      throw ArchiveError.listChanged
    }
    return EntryPage(entries: await names.unique(page.entries, in: folder), next: page.next)
  }

  private func read(_ folder: FolderId, cursor: String?) async throws -> EntryPage {
    switch folder.kind {
    case .root:
      return EntryPage(entries: rootFolders(), next: nil)
    case .libraries:
      let libraries = account.rights?.libraries ?? []
      return EntryPage(
        entries: libraries.map { self.folder(.init(.library, id: $0.id), $0.name) }, next: nil)
    case .savedViews:
      let views = try await api.savedViews().filter { $0.query != nil }
      return EntryPage(
        entries: views.map { self.folder(.init(.savedView, id: $0.id), $0.name) }, next: nil)
    case .correspondents: return try await metadata(.correspondents, as: .correspondent)
    case .documentTypes: return try await metadata(.documentTypes, as: .documentType)
    case .tags: return try await metadata(.tags, as: .tag)
    case .savedView:
      guard let query = try await api.savedViews().first(where: { $0.id == folder.id })?.query
      else { throw ArchiveError.notFound }
      return try await documents(query, in: folder, cursor: cursor)
    case .allDocuments, .library, .correspondent, .documentType, .tag:
      return try await documents(api.query(for: folder), in: folder, cursor: cursor)
    }
  }

  /// The item `id` by itself.
  func entry(_ id: EntryId) async throws -> ArchiveEntry {
    switch id {
    case .document(let document, let folder):
      let entry = self.entry(try await api.document(document), in: folder)
      return await names.unique([entry], in: folder)[0]
    case .folder(let folder):
      guard folder.kind.list != nil else { return fixedFolder(folder.kind) }
      guard let entry = try await page(of: folder.parent).entries.first(where: { $0.id == id })
      else { throw ArchiveError.notFound }
      return entry
    }
  }

  /// The pinned Documents, which the system keeps on the device.
  func pinnedEntries() async throws -> [ArchiveEntry] {
    var entries: [ArchiveEntry] = []
    for id in account.pinned ?? [] {
      do {
        entries.append(try await entry(.document(id, in: .allDocuments)))
      } catch ArchiveError.notFound, ArchiveError.forbidden {
        // Its pin goes when the app notices.
      }
    }
    return entries
  }

  /// Downloads the file of `document` into `directory`.
  func download(
    _ document: ArchiveEntry, into directory: URL,
    onStart: @escaping (Progress) -> Void = { _ in }
  ) async throws -> URL {
    guard case .document(let id, _) = document.id else { throw ArchiveError.notFound }
    return try await api.download(
      id, mimeType: document.mimeType ?? Self.pdf, into: directory, onStart: onStart)
  }

  // MARK: Folders

  private func rootFolders() -> [ArchiveEntry] {
    var kinds: [FolderId.Kind] = [.allDocuments]
    if account.rights?.hasLibraries == true { kinds.append(.libraries) }
    if account.rights?.readsSavedViews == true { kinds.append(.savedViews) }
    kinds += [.correspondents, .documentTypes, .tags]
    return kinds.map(fixedFolder)
  }

  private func fixedFolder(_ kind: FolderId.Kind) -> ArchiveEntry {
    let texts = account.texts
    let name: String
    switch kind {
    case .allDocuments: name = texts.allDocuments
    case .libraries: name = texts.libraries
    case .savedViews: name = texts.savedViews
    case .correspondents: name = texts.correspondents
    case .documentTypes: name = texts.documentTypes
    case .tags: name = texts.tags
    default: name = account.name
    }
    return folder(FolderId(kind), name)
  }

  private func folder(_ id: FolderId, _ name: String) -> ArchiveEntry {
    ArchiveEntry(
      id: .folder(id), name: FileNames.clean(name, untitled: account.texts.untitled))
  }

  private func metadata(_ list: FolderId.Kind, as kind: FolderId.Kind) async throws -> EntryPage {
    let items = try await api.metadata(list)
    let names = Dictionary(items.map { ($0.name, 1) }, uniquingKeysWith: +)
    return EntryPage(
      entries: items.map { item in
        var name = item.name
        // The same name may be in several Libraries.
        if names[name, default: 0] > 1,
          let library = account.rights?.libraries.first(where: { $0.id == item.libraryId })
        {
          name += " (\(library.name))"
        }
        return folder(FolderId(kind, id: item.id, libraryId: item.libraryId), name)
      }, next: nil)
  }

  // MARK: Documents

  private func documents(
    _ query: [String: String], in folder: FolderId, cursor: String?
  ) async throws -> EntryPage {
    let page = try await api.documents(query, cursor: cursor, limit: Self.pageSize)
    return EntryPage(entries: page.rows.map { entry($0, in: folder) }, next: page.next)
  }

  private func entry(_ row: DocumentRow, in folder: FolderId) -> ArchiveEntry {
    let mimeType = row.mimeType ?? Self.pdf
    let rights = account.rights
    let isOurs = row.userCanChange != false && rights?.writes(to: row.libraryId) == true
    return ArchiveEntry(
      id: .document(row.id, in: folder),
      name: FileNames.document(
        row.title, mimeType: mimeType, untitled: account.texts.untitled),
      mimeType: mimeType,
      date: row.date,
      contentVersion: row.modified.isEmpty ? "1" : row.modified,
      // Once per Document, not in every folder that shows it.
      isPinned: folder == .allDocuments && pinned.contains(row.id),
      canWrite: isOurs && rights?.edits == true && rights?.storesVersions == true,
      canRename: isOurs && rights?.edits == true,
      canDelete: isOurs && rights?.deletes == true,
      libraryId: row.libraryId)
  }
}
