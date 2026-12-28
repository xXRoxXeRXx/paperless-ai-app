import CryptoKit
import Foundation

/// What changed in the folders the system knows.
struct ArchiveChanges {
  var updated: [ArchiveEntry] = []
  var deleted: [EntryId] = []
  /// Names the state after these changes.
  var anchor = ""
}

/// What the extension last told the system, folder by folder: the Instance
/// sends no changes, so they are found by listing those folders again. Holds
/// ids and versions only, no titles.
actor SnapshotStore {
  private struct Contents: Codable {
    /// Names this file: anchors of a deleted one are not valid in the next.
    var epoch = UUID().uuidString
    var generation = 0
    var folders: [String: [String: String]] = [:]
    /// The state before, by which the system asks again when it did not get
    /// the last changes.
    var earlier: Earlier?
    /// Which entry has a name in a folder, by the checksum of the name.
    var names: [String: [String: String]] = [:]
  }

  private struct Earlier: Codable, Equatable {
    let generation: Int
    var folders: [String: [String: String]]
  }

  /// The pinned Documents are listed like a folder of their own.
  private static let pinned = "pinned"

  private let stored: StoredContents<Contents>

  /// Without a `file`, it lasts as long as the store.
  init(file: URL?) { stored = StoredContents(file: file, empty: Contents()) }

  /// `entries` of `folder` with a name no other entry there has. The system
  /// would rename one of two equal names itself, whatever their case. The
  /// first one seen keeps its name, others get their id.
  func unique(_ entries: [ArchiveEntry], in folder: FolderId) -> [ArchiveEntry] {
    let key = folder.rawValue
    let before = stored.value.names[key] ?? [:]
    var names = before
    var owned = Dictionary(
      names.map { ($0.value, $0.key) }, uniquingKeysWith: { first, _ in first })
    let result = entries.map { entry -> ArchiveEntry in
      let id = entry.id.rawValue
      let name = SHA256.hash(data: Data(entry.name.lowercased().utf8)).prefix(9)
        .map { String(format: "%02x", $0) }.joined()
      if let owner = names[name], owner != id {
        var entry = entry
        switch entry.id {
        case .document(let id, _): entry.name = FileNames.numbered(entry.name, id)
        case .folder(let folder): entry.name += " (\(folder.id ?? 0))"
        }
        return entry
      }
      if let old = owned[id], old != name { names[old] = nil }
      names[name] = id
      owned[id] = name
      return entry
    }
    if names != before { stored.value.names[key] = names }
    return result
  }

  /// Frees the names of entries that are not in `folder` any more.
  private static func freeNames(
    _ folder: String, _ versions: [String: String], in contents: inout Contents
  ) {
    contents.names[folder] = contents.names[folder]?.filter { versions[$0.value] != nil }
  }

  /// Names the state the system was last told; nil while that cannot be
  /// read.
  var anchor: String? { stored.isReadable ? Self.anchor(stored.value) : nil }

  private static func anchor(_ contents: Contents, _ generation: Int? = nil) -> String {
    "\(contents.epoch)/\(generation ?? contents.generation)"
  }

  /// The folders the system has listed, in a fixed order.
  var knownFolders: [FolderId] {
    stored.value.folders.keys.sorted().compactMap(FolderId.init(rawValue:))
  }

  /// `folder` was listed to its end, with the `versions` of its entries.
  func listed(_ folder: FolderId, versions: [String: String]) {
    var contents = stored.value
    contents.folders[folder.rawValue] = versions
    contents.earlier?.folders[folder.rawValue] = versions
    Self.freeNames(folder.rawValue, versions, in: &contents)
    stored.value = contents
  }

  /// The system keeps exactly these folders now; the others need not be
  /// listed again. One it has not listed here is found changed as a whole.
  func materialized(_ folders: Set<FolderId>) {
    func kept(_ known: [String: [String: String]]) -> [String: [String: String]] {
      var kept = known.filter { key, _ in
        key == Self.pinned || FolderId(rawValue: key).map(folders.contains) == true
      }
      for folder in folders where kept[folder.rawValue] == nil { kept[folder.rawValue] = [:] }
      return kept
    }
    var contents = stored.value
    contents.folders = kept(contents.folders)
    if let earlier = contents.earlier { contents.earlier?.folders = kept(earlier.folders) }
    if contents.folders != stored.value.folders || contents.earlier != stored.value.earlier {
      stored.value = contents
    }
  }

  /// Lists every known folder and the pinned Documents again and tells what
  /// is different since `anchor`; nil when `anchor` is neither the last one
  /// nor the one before, which the system uses again when an answer did not
  /// reach it. On an error nothing is taken over, so the next try finds the
  /// same changes.
  func changes(since anchor: String, _ browser: ArchiveBrowser) async throws -> ArchiveChanges? {
    // An anchor that only cannot be checked now is still valid.
    guard stored.isReadable else { throw ArchiveError.unreachable }
    let known = stored.value
    let base: Earlier
    if anchor == Self.anchor(known) {
      base = Earlier(generation: known.generation, folders: known.folders)
    } else if let earlier = known.earlier, anchor == Self.anchor(known, earlier.generation) {
      base = earlier
    } else {
      return nil
    }
    let before = base.folders
    var after: [String: [String: String]] = [:]
    var changes = ArchiveChanges()
    var updated: Set<EntryId> = []

    func take(_ entries: [ArchiveEntry], _ key: String) {
      after[key] = Dictionary(
        entries.map { ($0.id.rawValue, $0.version) }, uniquingKeysWith: { $1 })
      for entry in entries
      where before[key]?[entry.id.rawValue] != entry.version && updated.insert(entry.id).inserted {
        changes.updated.append(entry)
      }
    }

    for folder in knownFolders {
      let key = folder.rawValue
      do {
        take(try await Self.entries(of: folder, browser), key)
      } catch ArchiveError.notFound {
        // The folder is gone, and with it all it held.
      } catch let error as ArchiveError where error.isRefusal || error == .listChanged {
        // Only this folder cannot be listed: it stays as it was told.
        after[key] = before[key] ?? known.folders[key]
      }
    }
    let pinned = try await browser.pinnedEntries()
    if !pinned.isEmpty { take(pinned, Self.pinned) }

    var contents = stored.value
    // A folder listed for the first time meanwhile stays as it was told.
    for (key, listed) in contents.folders where known.folders[key] == nil { after[key] = listed }

    var deleted: Set<String> = []
    func findDeleted() {
      deleted = Set(before.values.flatMap(\.keys)).subtracting(after.values.flatMap(\.keys))
    }
    findDeleted()
    // A folder that is not in its list any more takes along what it held,
    // also when the Instance only refuses to list it.
    let gone = after.keys.filter(deleted.contains)
    if !gone.isEmpty {
      gone.forEach { after[$0] = nil }
      findDeleted()
    }
    changes.deleted = deleted.sorted().compactMap(EntryId.init(rawValue:))
    if after != contents.folders {
      contents.earlier = base
      contents.folders = after
      contents.generation += 1
      for (folder, versions) in after where folder != Self.pinned {
        Self.freeNames(folder, versions, in: &contents)
      }
      stored.value = contents
    }
    changes.anchor = Self.anchor(contents)
    return changes
  }

  /// Every entry of `folder`; read again when the list became shorter
  /// meanwhile.
  private static func entries(of folder: FolderId, _ browser: ArchiveBrowser) async throws
    -> [ArchiveEntry]
  {
    var tries = 0
    while true {
      do {
        var entries: [ArchiveEntry] = []
        var cursor: String?
        repeat {
          try Task.checkCancellation()
          let page = try await browser.page(of: folder, cursor: cursor)
          entries += page.entries
          cursor = page.next
        } while cursor != nil
        return entries
      } catch ArchiveError.listChanged where tries < 2 {
        tries += 1
      }
    }
  }
}
