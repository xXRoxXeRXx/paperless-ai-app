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
  }

  /// The pinned Documents are listed like a folder of their own.
  private static let pinned = "pinned"

  private let file: URL?
  private var contents: Contents

  /// Without a `file`, it lasts as long as the store.
  init(file: URL?) {
    self.file = file
    contents =
      file.flatMap { try? Data(contentsOf: $0) }
      .flatMap { try? JSONDecoder().decode(Contents.self, from: $0) } ?? Contents()
  }

  /// Names the state the system was last told.
  var anchor: String { "\(contents.epoch)/\(contents.generation)" }

  /// The folders the system has listed, in a fixed order.
  var knownFolders: [FolderId] {
    contents.folders.keys.sorted().compactMap(FolderId.init(rawValue:))
  }

  /// `folder` was listed to its end, with the `versions` of its entries.
  func listed(_ folder: FolderId, versions: [String: String]) {
    contents.folders[folder.rawValue] = versions
    save()
  }

  /// The system keeps exactly these folders now; the others need not be
  /// listed again. One it has not listed here is found changed as a whole.
  func materialized(_ folders: Set<FolderId>) {
    var kept = contents.folders.filter { key, _ in
      key == Self.pinned || FolderId(rawValue: key).map(folders.contains) == true
    }
    for folder in folders where kept[folder.rawValue] == nil { kept[folder.rawValue] = [:] }
    guard kept != contents.folders else { return }
    contents.folders = kept
    save()
  }

  /// Lists every known folder and the pinned Documents again and tells what
  /// is different since `anchor`; nil when `anchor` is not the last one. On
  /// an error nothing is taken over, so the next try finds the same changes.
  func changes(since anchor: String, _ browser: ArchiveBrowser) async throws -> ArchiveChanges? {
    guard anchor == self.anchor else { return nil }
    let before = contents.folders
    var after: [String: [String: String]] = [:]
    var changes = ArchiveChanges()
    var updated: Set<EntryId> = []

    func take(_ entries: [ArchiveEntry], _ key: String, _ versions: inout [String: String]) {
      for entry in entries {
        let id = entry.id.rawValue
        versions[id] = entry.version
        if before[key]?[id] != entry.version, updated.insert(entry.id).inserted {
          changes.updated.append(entry)
        }
      }
    }

    for folder in knownFolders {
      var versions: [String: String] = [:]
      var cursor: String?
      do {
        repeat {
          try Task.checkCancellation()
          let page = try await browser.page(of: folder, cursor: cursor)
          take(page.entries, folder.rawValue, &versions)
          cursor = page.next
        } while cursor != nil
      } catch ArchiveError.notFound {
        // The folder is gone, and with it all it held.
        continue
      }
      after[folder.rawValue] = versions
    }
    var versions: [String: String] = [:]
    take(try await browser.pinnedEntries(), Self.pinned, &versions)
    if !versions.isEmpty { after[Self.pinned] = versions }

    // A folder listed for the first time meanwhile stays as it was told.
    for (key, listed) in contents.folders where before[key] == nil { after[key] = listed }

    let left = Set(after.values.flatMap(\.keys))
    changes.deleted = Set(before.values.flatMap(\.keys)).subtracting(left)
      .sorted().compactMap(EntryId.init(rawValue:))
    if after != contents.folders {
      contents.folders = after
      contents.generation += 1
      save()
    }
    changes.anchor = self.anchor
    return changes
  }

  private func save() {
    guard let file, let data = try? JSONEncoder().encode(contents) else { return }
    try? FileManager.default.createDirectory(
      at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    // Readable in the background once the device was unlocked, as the
    // Accounts are.
    #if os(iOS)
      try? data.write(
        to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    #else
      try? data.write(to: file, options: .atomic)
    #endif
  }
}
