import Foundation

/// A small file of the extension, readable in the background once the
/// device was unlocked, as the Accounts are.
enum JSONFile {
  /// Nil when there is no such file, or none of this form. Throws when it
  /// cannot be read now, as before the device was first unlocked.
  static func read<T: Decodable>(_ file: URL?) throws -> T? {
    guard let file else { return nil }
    let data: Data
    do {
      data = try Data(contentsOf: file)
    } catch CocoaError.fileReadNoSuchFile {
      return nil
    }
    return try? JSONDecoder().decode(T.self, from: data)
  }

  static func write<T: Encodable>(_ contents: T, to file: URL?) {
    guard let file, let data = try? JSONEncoder().encode(contents) else { return }
    try? FileManager.default.createDirectory(
      at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    #if os(iOS)
      try? data.write(
        to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    #else
      try? data.write(to: file, options: .atomic)
    #endif
  }
}

/// What an actor keeps in a `JSONFile`. While the file cannot be read, it is
/// tried again at each use, and nothing replaces it.
final class StoredContents<Contents: Codable> {
  private let file: URL?
  private let empty: Contents
  private var known: Contents?

  init(file: URL?, empty: Contents) {
    self.file = file
    self.empty = empty
  }

  var isReadable: Bool {
    load()
    return known != nil
  }

  var value: Contents {
    get {
      load()
      return known ?? empty
    }
    set {
      load()
      guard known != nil else { return }
      known = newValue
      JSONFile.write(newValue, to: file)
    }
  }

  private func load() {
    guard known == nil else { return }
    do {
      known = try JSONFile.read(file) ?? empty
    } catch {
      // Tried again at the next use.
    }
  }
}
