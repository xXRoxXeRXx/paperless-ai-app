import FileProvider
import UniformTypeIdentifiers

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
    return cancellable(progress) { [session] in
      do {
        guard let id = EntryId(identifier), case .document(let document, _) = id else {
          throw ArchiveError.notFound
        }
        let browser = try session.browser()
        let entry = try await browser.entry(id)
        // Read before the file: a change in between is taken for a conflict
        // later, rather than overwritten.
        let revision = entry.canWrite ? try await browser.api.revision(of: document) : nil
        // The system takes the file from there without copying it.
        let file = try await browser.download(
          entry, into: session.manager().temporaryDirectoryURL()
        ) {
          progress.addChild($0, withPendingUnitCount: 99)
        }
        if entry.canWrite { await session.log.setRevision(revision, of: id) }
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
    let name = itemTemplate.filename
    // Folders of the archive are made in the app. What cannot be a Document
    // stays on the device, and is not lost.
    let type = itemTemplate.contentType ?? .data
    if type.conforms(to: .folder) || type.conforms(to: .package) || type.conforms(to: .symbolicLink)
      || type.conforms(to: .aliasFile) || name.hasPrefix(".") || name.hasPrefix("~$")
    {
      completionHandler(nil, [], false, NSFileProviderError(.excludedFromSync))
      return Progress()
    }
    guard let url else {
      // A local entry without its file, found while importing again: the
      // archive has the Document, or it is gone.
      completionHandler(nil, [], false, nil)
      return Progress()
    }
    let progress = Progress(totalUnitCount: 100)
    return cancellable(progress) { [session] in
      do {
        guard case .folder(let folder)? = EntryId(itemTemplate.parentItemIdentifier) else {
          throw ArchiveError.forbidden
        }
        let entry = try await session.writer().add(
          url, name: name, to: folder, item: itemTemplate.itemIdentifier.rawValue
        ) { progress.addChild($0, withPendingUnitCount: 90) }
        progress.completedUnitCount = 100
        completionHandler(entry.map(FileProviderItem.init), [], false, nil)
        if case .document(let id, _)? = entry?.id { await session.changed(id, .added) }
      } catch {
        completionHandler(nil, [], false, fileProviderError(error))
      }
    }
  }

  func modifyItem(
    _ item: NSFileProviderItem, baseVersion version: NSFileProviderItemVersion,
    changedFields: NSFileProviderItemFields, contents newContents: URL?,
    options: NSFileProviderModifyItemOptions = [], request: NSFileProviderRequest,
    completionHandler: @escaping (
      NSFileProviderItem?, NSFileProviderItemFields, Bool, Error?
    ) -> Void
  ) -> Progress {
    // Dates, tags and "last used" of the Files app stay on the device. A
    // move is not taken over: the answer names the folder it stays in.
    if changedFields.isDisjoint(with: [.contents, .filename, .parentItemIdentifier]) {
      completionHandler(item, [], false, nil)
      return Progress()
    }
    let progress = Progress(totalUnitCount: 100)
    return cancellable(progress) { [session] in
      do {
        guard let id = EntryId(item.itemIdentifier) else { throw ArchiveError.notFound }
        let writer = try session.writer()
        var entry: ArchiveEntry
        do {
          entry = try await writer.browser.entry(id)
        } catch ArchiveError.notFound {
          // Deleted on the Instance meanwhile: a changed file is kept as a
          // new Document before the system drops it.
          if case .document(let document, _) = id, changedFields.contains(.contents),
            let newContents
          {
            _ = try await writer.add(
              newContents, name: item.filename, to: .allDocuments, item: id.rawValue)
            await session.changed(document, .added)
          }
          throw ArchiveError.notFound
        }
        var fetchAgain = false
        if case .document(let document, _) = id {
          if changedFields.contains(.contents), let newContents {
            let stored = try await writer.replace(entry, with: newContents) {
              progress.addChild($0, withPendingUnitCount: 80)
            }
            // The change became a new Document: this one keeps its file.
            fetchAgain = !stored
            await session.changed(document, stored ? .file : .added)
          }
          if changedFields.contains(.filename) {
            try await writer.rename(entry, to: item.filename)
            await session.changed(document, .details)
          }
          entry = try await writer.browser.entry(id)
        }
        progress.completedUnitCount = 100
        completionHandler(FileProviderItem(entry), [], fetchAgain, nil)
      } catch {
        completionHandler(nil, [], false, fileProviderError(error, for: item.itemIdentifier))
      }
    }
  }

  func deleteItem(
    identifier: NSFileProviderItemIdentifier, baseVersion version: NSFileProviderItemVersion,
    options: NSFileProviderDeleteItemOptions = [], request: NSFileProviderRequest,
    completionHandler: @escaping (Error?) -> Void
  ) -> Progress {
    guard case .document(let id, _)? = EntryId(identifier) else {
      completionHandler(NSFileProviderError(.deletionRejected))
      return Progress()
    }
    let progress = Progress(totalUnitCount: 1)
    return cancellable(progress) { [session] in
      do {
        try await session.writer().delete(id)
        progress.completedUnitCount = 1
        completionHandler(nil)
        await session.changed(id, .deleted)
      } catch ArchiveError.forbidden {
        // The system puts the file back.
        completionHandler(NSFileProviderError(.deletionRejected))
      } catch {
        completionHandler(fileProviderError(error, for: identifier))
      }
    }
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
