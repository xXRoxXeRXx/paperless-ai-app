import FileProvider

/// The Account of one location and what the extension keeps about it.
final class ArchiveSession {
  let snapshots: SnapshotStore
  private let id: String
  private let store = FilesAccountStore(accessGroup: FilesShared.keychainGroup)
  private let lock = NSLock()
  private var current: ArchiveBrowser?

  init(_ domain: NSFileProviderDomain) {
    id = domain.identifier.rawValue
    snapshots = SnapshotStore(file: FilesShared.snapshotFile(of: id))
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
      let browser = ArchiveBrowser(account, api: try archiveAPI(for: account.account))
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
