import FileProvider

/// The Account of one location and what the extension keeps about it.
final class ArchiveSession {
  let snapshots: SnapshotStore
  let log: WriteLog
  private let domain: NSFileProviderDomain
  private let directory: URL?
  private let id: String
  private let store = FilesAccountStore(accessGroup: FilesShared.keychainGroup)
  private let lock = NSLock()
  private var current: ArchiveBrowser?

  init(_ domain: NSFileProviderDomain) {
    id = domain.identifier.rawValue
    self.domain = domain
    directory = FilesShared.directory(of: id)
    snapshots = SnapshotStore(file: directory?.appendingPathComponent("snapshots.json"))
    log = WriteLog(file: directory?.appendingPathComponent("writes.json"))
  }

  func manager() throws -> NSFileProviderManager {
    guard let manager = NSFileProviderManager(for: domain) else { throw ArchiveError.notFound }
    return manager
  }

  func writer() throws -> ArchiveWriter {
    ArchiveWriter(
      browser: try browser(), log: log, directory: try manager().temporaryDirectoryURL())
  }

  /// Something was changed here: the other folders that show the Document
  /// follow, and so do the app's views.
  func changed(_ id: Int, _ kind: ArchiveChange.Kind) async {
    ArchiveChange(documentId: id, kind: kind).leave(in: directory)
    CFNotificationCenterPostNotification(
      CFNotificationCenterGetDarwinNotifyCenter(),
      CFNotificationName(FilesShared.changeNotification as CFString), nil, nil, true)
    try? await manager().signalEnumerator(for: .workingSet)
  }

  /// The archive with the credentials the app publishes now. One that is
  /// still in use elsewhere ends its requests on its own.
  func browser() throws -> ArchiveBrowser {
    try lock.withLock {
      guard let account = try store.read(id) else {
        current = nil
        throw ArchiveError.notSignedIn
      }
      if let current, current.account == account { return current }
      let browser = ArchiveBrowser(account, api: try archiveAPI(for: account.account), names: snapshots)
      current = browser
      return browser
    }
  }
}

/// `error` as the system understands it: whether it tries again, asks to
/// sign in or gives up depends on it.
func fileProviderError(_ error: Error, for identifier: NSFileProviderItemIdentifier? = nil) -> Error
{
  switch error {
  case is CancellationError:
    return CocoaError(.userCancelled)
  case ArchiveError.notSignedIn:
    return NSFileProviderError(.notAuthenticated)
  case ArchiveError.unreachable, is KeychainError:
    // The Keychain is closed until the device was unlocked once.
    return NSFileProviderError(.serverUnreachable)
  case ArchiveError.listChanged:
    // The system lists the folder anew.
    return NSFileProviderError(.pageExpired)
  case ArchiveError.notFound:
    if let identifier { return NSError.fileProviderErrorForNonExistentItem(withIdentifier: identifier) }
    return NSFileProviderError(.noSuchItem)
  case let error as ArchiveError:
    return NSFileProviderError(
      .cannotSynchronize, userInfo: [NSUnderlyingErrorKey: error as NSError])
  default:
    return error
  }
}

/// Runs `work`, ended when the returned progress is cancelled.
func cancellable(_ progress: Progress, _ work: @escaping () async -> Void) -> Progress {
  let task = Task { await work() }
  progress.cancellationHandler = { task.cancel() }
  return progress
}
