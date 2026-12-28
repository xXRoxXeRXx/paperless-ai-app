import FileProvider
import UniformTypeIdentifiers

extension NSFileProviderItemIdentifier {
  init(_ id: EntryId) {
    self = id == .folder(.root) ? .rootContainer : Self(rawValue: id.rawValue)
  }
}

extension EntryId {
  init?(_ identifier: NSFileProviderItemIdentifier) {
    if identifier == .rootContainer {
      self = .folder(.root)
    } else {
      self.init(rawValue: identifier.rawValue)
    }
  }
}

/// An `ArchiveEntry` as the system takes it.
final class FileProviderItem: NSObject, NSFileProviderItem {
  private let entry: ArchiveEntry

  init(_ entry: ArchiveEntry) { self.entry = entry }

  var itemIdentifier: NSFileProviderItemIdentifier { .init(entry.id) }
  var parentItemIdentifier: NSFileProviderItemIdentifier { .init(.folder(entry.id.parent)) }
  var filename: String { entry.name }

  var contentType: UTType {
    guard let mimeType = entry.mimeType else { return .folder }
    // The type has to match the extension of the name.
    return UTType(filenameExtension: (entry.name as NSString).pathExtension)
      ?? UTType(mimeType: mimeType) ?? .data
  }

  var capabilities: NSFileProviderItemCapabilities {
    // Without the right to add, the system could not fill a folder itself.
    entry.mimeType == nil
      ? [.allowsReading, .allowsContentEnumerating, .allowsAddingSubItems] : .allowsReading
  }

  var creationDate: Date? { entry.date }
  var contentModificationDate: Date? { entry.date }

  var itemVersion: NSFileProviderItemVersion {
    NSFileProviderItemVersion(
      contentVersion: Data(entry.contentVersion.utf8),
      metadataVersion: Data(entry.metadataVersion.utf8))
  }

  var contentPolicy: NSFileProviderContentPolicy {
    entry.isPinned ? .downloadEagerlyAndKeepDownloaded : .inherited
  }
}
