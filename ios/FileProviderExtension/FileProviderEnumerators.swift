import FileProvider

/// The entries of one folder, page by page. Says nothing of changes: those
/// come through the working set.
final class FolderEnumerator: NSObject, NSFileProviderEnumerator {
  private let folder: FolderId
  private let session: ArchiveSession
  private let lock = NSLock()
  private var task: Task<Void, Never>?

  /// The cursors handed out, as a page may only be 500 bytes long.
  private var cursors: [String] = []
  private var versions: [String: String] = [:]

  init(_ folder: FolderId, _ session: ArchiveSession) {
    self.folder = folder
    self.session = session
  }

  func invalidate() { lock.withLock { task }?.cancel() }

  func enumerateItems(
    for observer: NSFileProviderEnumerationObserver, startingAt page: NSFileProviderPage
  ) {
    var cursor: String?
    if page.isInitial {
      lock.withLock {
        cursors = []
        versions = [:]
      }
    } else {
      let number = Int(String(decoding: page.rawValue, as: UTF8.self))
      cursor = lock.withLock { number.flatMap { cursors.indices.contains($0) ? cursors[$0] : nil } }
      guard cursor != nil else {
        observer.finishEnumeratingWithError(NSFileProviderError(.pageExpired))
        return
      }
    }
    let task = Task { [folder, session] in
      do {
        let page = try await session.browser().page(of: folder, cursor: cursor)
        let (next, versions) = lock.withLock {
          for entry in page.entries { self.versions[entry.id.rawValue] = entry.version }
          let next = page.next.map { cursor -> NSFileProviderPage in
            cursors.append(cursor)
            return NSFileProviderPage(Data("\(cursors.count - 1)".utf8))
          }
          return (next, self.versions)
        }
        if next == nil { await session.snapshots.listed(folder, versions: versions) }
        observer.didEnumerate(page.entries.map(FileProviderItem.init))
        observer.finishEnumerating(upTo: next)
      } catch {
        observer.finishEnumeratingWithError(
          fileProviderError(error, for: .init(.folder(folder))))
      }
    }
    lock.withLock { self.task = task }
  }
}

/// The pinned Documents, and every change in the folders the system knows.
final class WorkingSetEnumerator: NSObject, NSFileProviderEnumerator {
  private let session: ArchiveSession
  private let lock = NSLock()
  private var task: Task<Void, Never>?

  init(_ session: ArchiveSession) { self.session = session }

  func invalidate() { lock.withLock { task }?.cancel() }

  func enumerateItems(
    for observer: NSFileProviderEnumerationObserver, startingAt page: NSFileProviderPage
  ) {
    run {
      do {
        let entries = try await self.session.browser().pinnedEntries()
        observer.didEnumerate(entries.map(FileProviderItem.init))
        observer.finishEnumerating(upTo: nil)
      } catch {
        observer.finishEnumeratingWithError(fileProviderError(error))
      }
    }
  }

  func enumerateChanges(
    for observer: NSFileProviderChangeObserver, from anchor: NSFileProviderSyncAnchor
  ) {
    run {
      let snapshots = self.session.snapshots
      do {
        let known = String(decoding: anchor.rawValue, as: UTF8.self)
        guard let changes = try await snapshots.changes(since: known, self.session.browser())
        else {
          observer.finishEnumeratingWithError(NSFileProviderError(.syncAnchorExpired))
          return
        }
        if !changes.updated.isEmpty { observer.didUpdate(changes.updated.map(FileProviderItem.init)) }
        if !changes.deleted.isEmpty {
          observer.didDeleteItems(
            withIdentifiers: changes.deleted.map(NSFileProviderItemIdentifier.init))
        }
        observer.finishEnumeratingChanges(
          upTo: NSFileProviderSyncAnchor(Data(changes.anchor.utf8)), moreComing: false)
      } catch {
        observer.finishEnumeratingWithError(fileProviderError(error))
      }
    }
  }

  func currentSyncAnchor(completionHandler: @escaping (NSFileProviderSyncAnchor?) -> Void) {
    Task {
      let anchor = await session.snapshots.anchor
      completionHandler(anchor.map { NSFileProviderSyncAnchor(Data($0.utf8)) })
    }
  }

  private func run(_ work: @escaping () async -> Void) {
    let task = Task { await work() }
    lock.withLock { self.task = task }
  }
}

/// Nothing: the trash stays in the app.
final class EmptyEnumerator: NSObject, NSFileProviderEnumerator {
  func invalidate() {}

  func enumerateItems(
    for observer: NSFileProviderEnumerationObserver, startingAt page: NSFileProviderPage
  ) {
    observer.finishEnumerating(upTo: nil)
  }
}

/// Collects the folders the system keeps.
final class MaterializedFolders: NSObject, NSFileProviderEnumerationObserver {
  private let enumerator: NSFileProviderEnumerator
  private let done: (Set<FolderId>?) -> Void

  /// Itself, until the enumeration has ended.
  private var keep: MaterializedFolders?
  private var folders: Set<FolderId> = []

  init(_ enumerator: NSFileProviderEnumerator, done: @escaping (Set<FolderId>?) -> Void) {
    self.enumerator = enumerator
    self.done = done
  }

  func start() {
    keep = self
    enumerator.enumerateItems(
      for: self, startingAt: NSFileProviderPage(NSFileProviderPage.initialPageSortedByName as Data))
  }

  func didEnumerate(_ items: [NSFileProviderItemProtocol]) {
    for item in items {
      if case .folder(let folder)? = EntryId(item.itemIdentifier) { folders.insert(folder) }
    }
  }

  func finishEnumerating(upTo nextPage: NSFileProviderPage?) {
    if let nextPage {
      enumerator.enumerateItems(for: self, startingAt: nextPage)
    } else {
      enumerator.invalidate()
      done(folders)
      keep = nil
    }
  }

  func finishEnumeratingWithError(_ error: Error) {
    enumerator.invalidate()
    done(nil)
    keep = nil
  }
}

extension NSFileProviderPage {
  fileprivate var isInitial: Bool {
    rawValue == NSFileProviderPage.initialPageSortedByName as Data
      || rawValue == NSFileProviderPage.initialPageSortedByDate as Data
  }
}
