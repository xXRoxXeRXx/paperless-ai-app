import CryptoKit
import Foundation

/// What other apps change in the archive of one Account. The system keeps
/// each change until it is told that it worked, and tries again otherwise,
/// so nothing here is queued (ADR 0012).
struct ArchiveWriter {
  let browser: ArchiveBrowser
  let log: WriteLog
  /// For the bodies of uploads.
  let directory: URL
  var wait: () async throws -> Void = { try await Task.sleep(nanoseconds: 2_000_000_000) }

  /// How often a task is asked for: about five minutes.
  var checks = 150

  private var api: ArchiveAPI { browser.api }

  /// Adds `file`, saved as `name` into `folder`, to the archive. `item`
  /// names it across repeated tries. Nil when the Instance took it without
  /// saying as which Document.
  ///
  /// Only a Library's folder decides where it goes. A file saved into a tag
  /// or a Saved View is added all the same, and is shown in All documents.
  func add(
    _ file: URL, name: String, to folder: FolderId, item: String,
    onStart: @escaping (Progress) -> Void = { _ in }
  ) async throws -> ArchiveEntry? {
    let rights = browser.account.rights
    let library =
      folder.kind == .library ? folder.id : folder.libraryId ?? rights?.uploadLibrary
    if let rights, !rights.uploads || (library != nil && !rights.writes(to: library)) {
      throw ArchiveError.forbidden
    }
    let checksums = try Self.checksums(of: file)
    let id = try await add(
      file, checksums, name: name, library: library, item: item, onStart: onStart)
    guard let id else { return nil }
    let shown = folder.kind == .library ? folder : .allDocuments
    do {
      return try await browser.entry(.document(id, in: shown))
    } catch ArchiveError.notFound {
      // The same file as a Document in the Trash.
      throw ArchiveError.fileRefused
    }
  }

  private func add(
    _ file: URL, _ checksums: Checksums, name: String, library: Int?, item: String,
    onStart: @escaping (Progress) -> Void
  ) async throws -> Int? {
    let key = Self.hex(SHA256.hash(data: Data("\(item)/\(checksums.sha256)".utf8)).prefix(16))
    var task = await log.task(key)
    if task == nil {
      if browser.account.account.instanceType == .paperlessNgx,
        let held = try await api.find(checksums)
      {
        return held
      }
      let sent = try await api.add(
        file, name: name, library: library, key: key, directory: directory, onStart: onStart)
      switch sent {
      case .document(let id): return id
      case .taken: return try await api.find(checksums)
      case .task(let started):
        task = started
        await log.setTask(started, for: key)
      }
    }
    guard let task else { return nil }
    let state = try await finish(task) { try await api.find(checksums).map { .stored($0) } }
    await log.setTask(nil, for: key)
    switch state {
    case .stored(let id?), .duplicate(let id?): return id
    case .stored(nil), .duplicate(nil): return try await api.find(checksums)
    case .failed, .running: throw ArchiveError.fileRefused
    }
  }

  /// Follows `task` to its end. A user who may not see tasks is told by
  /// `other`. When it takes too long, the system tries again later.
  private func finish(_ task: String, other: () async throws -> TaskState?) async throws
    -> TaskState
  {
    for _ in 0..<checks {
      do {
        let state = try await api.task(task)
        if state != .running { return state }
      } catch ArchiveError.forbidden {
        if let state = try await other() { return state }
      }
      try await wait()
    }
    throw ArchiveError.unreachable
  }

  /// Gives `document` the title of the file name `name`.
  func rename(_ document: ArchiveEntry, to name: String) async throws {
    guard case .document(let id, _) = document.id else { throw ArchiveError.forbidden }
    let row = try await api.document(id)
    guard
      let title = FileNames.title(
        name, id: id, shown: document.name, title: row.title,
        mimeType: document.mimeType ?? ArchiveBrowser.pdf)
    else { return }
    try await api.rename(id, title: title)
  }

  /// Stores `file` as a new version of `document`. When the Document has
  /// changed on the Instance since the system read it, or takes no new
  /// file, the change is not lost: it is added as a new Document, and this
  /// is false.
  func replace(
    _ document: ArchiveEntry, with file: URL,
    onStart: @escaping (Progress) -> Void = { _ in }
  ) async throws -> Bool {
    guard case .document(let id, _) = document.id else { throw ArchiveError.forbidden }
    let checksums = try Self.checksums(of: file)
    if document.canWrite {
      do {
        if try await store(id, file, checksums, name: document.name, onStart: onStart) {
          await log.setReplacement(nil, of: id)
          await log.setRevision(try? await api.revision(of: id), of: id)
          return true
        }
      } catch ArchiveError.fileRefused {
        // Kept as a new Document.
      }
    }
    _ = try await add(
      file, checksums, name: document.name, library: document.libraryId,
      item: document.id.rawValue, onStart: onStart)
    await log.setReplacement(nil, of: id)
    return false
  }

  /// False when the Document has another file than the one that was changed.
  private func store(
    _ id: Int, _ file: URL, _ checksums: Checksums, name: String,
    onStart: @escaping (Progress) -> Void
  ) async throws -> Bool {
    let now = try await api.revision(of: id)
    func isStored() async throws -> TaskState? {
      let current = try await api.revision(of: id)
      return current != nil && current != now ? .stored(id) : nil
    }
    var pending = await log.replacement(of: id)
    if pending?.sha256 != checksums.sha256 { pending = nil }
    if let pending, let before = pending.before, let now, before != now {
      // The answer to an earlier try was lost, but it worked.
      return true
    }
    if pending == nil {
      if let known = await log.revision(of: id), let now, known != now { return false }
      pending = WriteLog.Replacement(sha256: checksums.sha256, before: now)
      await log.setReplacement(pending, of: id)
    }
    if pending?.task == nil {
      let sent = try await api.replace(
        id, with: file, name: name, directory: directory, onStart: onStart)
      switch sent {
      case .document(let stored):
        // Another one already has the file.
        if stored != id { throw ArchiveError.fileRefused }
        return true
      case .taken: throw ArchiveError.fileRefused
      case .task(let task):
        pending?.task = task
        await log.setReplacement(pending, of: id)
      }
    }
    guard let task = pending?.task else { return false }
    switch try await finish(task, other: isStored) {
    case .stored, .duplicate(id): return true
    default: throw ArchiveError.fileRefused
    }
  }

  /// Deletes the Document; one that is gone already is no failure.
  func delete(_ id: Int) async throws {
    do {
      try await api.delete(id)
    } catch ArchiveError.notFound {}
    await log.setRevision(nil, of: id)
    await log.setReplacement(nil, of: id)
  }

  static func checksums(of file: URL) throws -> Checksums {
    var sha256 = SHA256()
    var md5 = Insecure.MD5()
    try file.readChunks {
      sha256.update(data: $0)
      md5.update(data: $0)
    }
    return Checksums(sha256: hex(sha256.finalize()), md5: hex(md5.finalize()))
  }

  private static func hex<S: Sequence>(_ bytes: S) -> String where S.Element == UInt8 {
    bytes.map { String(format: "%02x", $0) }.joined()
  }
}
