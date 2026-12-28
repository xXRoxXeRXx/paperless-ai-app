import FileProvider

/// The archive of one Account as a location in the Files app (ADR 0012).
/// The system starts it without the app and keeps the local copies; what it
/// asks for is read live from the Instance.
final class FileProviderExtension: NSObject, NSFileProviderReplicatedExtension {
  private let domain: NSFileProviderDomain
  private let session: ArchiveSession

  required init(domain: NSFileProviderDomain) {
    self.domain = domain
    session = ArchiveSession(domain)
    super.init()
  }

  func invalidate() {}

  func item(
    for identifier: NSFileProviderItemIdentifier, request: NSFileProviderRequest,
    completionHandler: @escaping (NSFileProviderItem?, Error?) -> Void
  ) -> Progress {
    let progress = Progress(totalUnitCount: 1)
    return cancellable(progress) { [session] in
      do {
        guard let id = EntryId(identifier) else { throw ArchiveError.notFound }
        let item = FileProviderItem(try await session.browser().entry(id))
        progress.completedUnitCount = 1
        completionHandler(item, nil)
      } catch {
        completionHandler(nil, fileProviderError(error, for: identifier))
      }
    }
  }

  func fetchContents(
    for identifier: NSFileProviderItemIdentifier, version requestedVersion: NSFileProviderItemVersion?,
    request: NSFileProviderRequest,
    completionHandler: @escaping (URL?, NSFileProviderItem?, Error?) -> Void
  ) -> Progress {
    let progress = Progress(totalUnitCount: 100)
    return cancellable(progress) { [session, domain] in
      do {
        guard let id = EntryId(identifier), case .document = id,
          let manager = NSFileProviderManager(for: domain)
        else { throw ArchiveError.notFound }
        let browser = try session.browser()
        let entry = try await browser.entry(id)
        // The system takes the file from there without copying it.
        let file = try await browser.download(entry, into: manager.temporaryDirectoryURL()) {
          progress.addChild($0, withPendingUnitCount: 99)
        }
        // An app waiting for the file may hang on an unfinished progress.
        progress.completedUnitCount = 100
        completionHandler(file, FileProviderItem(entry), nil)
      } catch {
        completionHandler(nil, nil, fileProviderError(error, for: identifier))
      }
    }
  }

  func createItem(
    basedOn itemTemplate: NSFileProviderItem, fields: NSFileProviderItemFields,
    contents url: URL?, options: NSFileProviderCreateItemOptions = [],
    request: NSFileProviderRequest,
    completionHandler: @escaping (
      NSFileProviderItem?, NSFileProviderItemFields, Bool, Error?
    ) -> Void
  ) -> Progress {
    // Stays on the device, and is not lost.
    completionHandler(nil, [], false, NSFileProviderError(.excludedFromSync))
    return Progress()
  }

  func modifyItem(
    _ item: NSFileProviderItem, baseVersion version: NSFileProviderItemVersion,
    changedFields: NSFileProviderItemFields, contents newContents: URL?,
    options: NSFileProviderModifyItemOptions = [], request: NSFileProviderRequest,
    completionHandler: @escaping (
      NSFileProviderItem?, NSFileProviderItemFields, Bool, Error?
    ) -> Void
  ) -> Progress {
    // Dates, tags and "last used" of the Files app stay on the device.
    let refused: NSFileProviderItemFields = [.contents, .filename, .parentItemIdentifier]
    if changedFields.isDisjoint(with: refused) {
      completionHandler(item, [], false, nil)
    } else {
      completionHandler(nil, [], false, NSFileProviderError(.cannotSynchronize))
    }
    return Progress()
  }

  func deleteItem(
    identifier: NSFileProviderItemIdentifier, baseVersion version: NSFileProviderItemVersion,
    options: NSFileProviderDeleteItemOptions = [], request: NSFileProviderRequest,
    completionHandler: @escaping (Error?) -> Void
  ) -> Progress {
    completionHandler(NSFileProviderError(.deletionRejected))
    return Progress()
  }

  func enumerator(
    for containerItemIdentifier: NSFileProviderItemIdentifier, request: NSFileProviderRequest
  ) throws -> NSFileProviderEnumerator {
    switch containerItemIdentifier {
    case .workingSet: return WorkingSetEnumerator(session)
    case .trashContainer: return EmptyEnumerator()
    default:
      guard case .folder(let folder)? = EntryId(containerItemIdentifier) else {
        throw NSError.fileProviderErrorForNonExistentItem(withIdentifier: containerItemIdentifier)
      }
      return FolderEnumerator(folder, session)
    }
  }

  func materializedItemsDidChange(completionHandler: @escaping () -> Void) {
    guard let manager = NSFileProviderManager(for: domain) else {
      completionHandler()
      return
    }
    MaterializedFolders(manager.enumeratorForMaterializedItems()) { [session] folders in
      Task {
        if let folders { await session.snapshots.materialized(folders) }
        completionHandler()
      }
    }.start()
  }
}

extension FileProviderExtension: NSFileProviderThumbnailing {
  func fetchThumbnails(
    for itemIdentifiers: [NSFileProviderItemIdentifier], requestedSize size: CGSize,
    perThumbnailCompletionHandler: @escaping (
      NSFileProviderItemIdentifier, Data?, Error?
    ) -> Void,
    completionHandler: @escaping (Error?) -> Void
  ) -> Progress {
    let progress = Progress(totalUnitCount: Int64(itemIdentifiers.count))
    return cancellable(progress) { [session] in
      // One after another: the extension has little memory.
      for identifier in itemIdentifiers {
        if Task.isCancelled { break }
        do {
          guard case .document(let id, _)? = EntryId(identifier) else {
            throw ArchiveError.notFound
          }
          perThumbnailCompletionHandler(
            identifier, try await session.browser().api.thumbnail(id), nil)
        } catch {
          perThumbnailCompletionHandler(
            identifier, nil, fileProviderError(error, for: identifier))
        }
        progress.completedUnitCount += 1
      }
      completionHandler(Task.isCancelled ? CocoaError(.userCancelled) : nil)
    }
  }
}
