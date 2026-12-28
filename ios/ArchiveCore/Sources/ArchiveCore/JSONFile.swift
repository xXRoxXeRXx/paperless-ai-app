import Foundation

/// A small file of the extension, readable in the background once the
/// device was unlocked, as the Accounts are.
enum JSONFile {
  static func read<T: Decodable>(_ file: URL?) -> T? {
    file.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(T.self, from: $0) }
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
