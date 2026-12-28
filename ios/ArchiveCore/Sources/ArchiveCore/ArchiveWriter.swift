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

  /// How long a task may run before it is given up.
  private static let longest: TimeInterval = 24 * 60 * 60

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
    let added = try await add(
      file, checksums, name: name, library: library, item: item, onStart: onStart)
    guard let (id, isNew) = added else { return nil }
    let shown = EntryId.document(id, in: folder.kind == .library ? folder : .allDocuments)
    do {
      let entry = try await browser.entry(shown)
      if entry.canWrite {
        // The system has the file already and will not ask for it.
        let revision = try? await api.revision(of: id)
        let isOwn = revision.map { isNew || api.isOwn($0, after: nil, checksums) } ?? false
        await log.setRevision(isOwn ? revision : nil, of: shown)
      }
      return entry
    } catch ArchiveError.notFound {
      // The same file as a Document in the Trash.
      throw ArchiveError.fileRefused
    }
  }

  private func add(
    _ file: URL, _ checksums: Checksums, name: String, library: Int?, item: String,
    onStart: @escaping (Progress) -> Void
  ) async throws -> (id: Int, isNew: Bool)? {
    func found() async throws -> (id: Int, isNew: Bool)? {
      try await api.find(checksums).map { ($0, false) }
    }
    let key = Self.hex(SHA256.hash(data: Data("\(item)/\(checksums.sha256)".utf8)).prefix(16))
    var task = await log.task(key)
    if task == nil {
      if browser.account.account.instanceType == .paperlessNgx,
        let held = try await found()
      {
        return held
      }
      let sent = try await api.add(
        file, name: name, library: library, key: key, directory: directory, onStart: onStart)
      switch sent {
      case .document(let id, let isNew): return (id, isNew)
      case .taken: return try await found()
      case .task(let id):
        task = WriteLog.Started(id: id)
        await log.setTask(task, for: key)
      }
    }
    guard let task else { return nil }
    let state = try await finish(task) { try await api.find(checksums).map { .stored($0) } }
    await log.setTask(nil, for: key)
    switch state {
    case .stored(let id?): return (id, true)
    case .duplicate(let id?): return (id, false)
    case .stored(nil), .duplicate(nil): return try await found()
    // Looked for and, if need be, sent again at the next try.
    case .unknown: throw ArchiveError.unreachable
    case .failed, .running: throw ArchiveError.fileRefused
    }
  }

  /// Follows `task` to its end. When the Instance does not show it, as to a
  /// user who may not see tasks, `other` tells whether it is done. One that
  /// still runs is asked for again when the system tries again; one that
  /// stays out of sight, or runs for a day, ends as `.unknown`.
  private func finish(_ task: WriteLog.Started, other: () async throws -> TaskState?) async throws
    -> TaskState
  {
    var isRunning = false
    for _ in 0..<checks {
      var state = TaskState.unknown
      do {
        state = try await api.task(task.id)
      } catch ArchiveError.forbidden {}
      if state == .unknown { state = try await other() ?? .unknown }
      if state != .unknown, state != .running { return state }
      isRunning = state == .running
      try await wait()
    }
    if isRunning, Date().timeIntervalSince(task.since) < Self.longest {
      throw ArchiveError.unreachable
    }
    return .unknown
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
  /// another file on the Instance than the one that was changed, or takes no
  /// new one, the change is not lost: it is added as a new Document, and
  /// this is false.
  func replace(
    _ document: ArchiveEntry, with file: URL,
    onStart: @escaping (Progress) -> Void = { _ in }
  ) async throws -> Bool {
    guard case .document(let id, _) = document.id else { throw ArchiveError.forbidden }
    let checksums = try Self.checksums(of: file)
    if document.canWrite {
      do {
        if try await store(id, document, file, checksums, onStart: onStart) {
          // Unless it is our own, the file the system has is out of date.
          let before = await log.replacement(of: document.id)?.before
          let revision = try? await api.revision(of: id)
          let isOwn = revision.map { api.isOwn($0, after: before, checksums) } ?? false
          await log.setRevision(isOwn ? revision : nil, of: document.id)
          await log.setReplacement(nil, of: document.id)
          return true
        }
      } catch let error as ArchiveError where error.isRefusal {
        // Kept as a new Document.
      }
    }
    await log.setReplacement(
      WriteLog.Replacement(sha256: checksums.sha256, before: nil, isRefused: true),
      of: document.id)
    _ = try await add(
      file, checksums, name: document.name, library: document.libraryId,
      item: document.id.rawValue, onStart: onStart)
    await log.setReplacement(nil, of: document.id)
    return false
  }

  /// False when the Document has another file than the one that was changed,
  /// or when it is not known which one that was.
  private func store(
    _ id: Int, _ document: ArchiveEntry, _ file: URL, _ checksums: Checksums,
    onStart: @escaping (Progress) -> Void
  ) async throws -> Bool {
    var pending = await log.replacement(of: document.id)
    if pending?.sha256 != checksums.sha256 { pending = nil }
    if pending?.isRefused == true { return false }
    let now = try await api.revision(of: id)
    if let pending {
      if pending.task == nil, let now, pending.before != now {
        // An earlier try may have worked although its answer was lost, or
        // someone else has replaced the file.
        return try await api.isStored(checksums, in: id)
      }
    } else {
      if let now, await log.revision(of: document.id) != now { return false }
      pending = WriteLog.Replacement(sha256: checksums.sha256, before: now)
      await log.setReplacement(pending, of: document.id)
    }
    if pending?.task == nil {
      let sent = try await api.replace(
        id, with: file, name: document.name, directory: directory, onStart: onStart)
      switch sent {
      case .document(let stored, _):
        // Another one already has the file.
        if stored != id { throw ArchiveError.fileRefused }
        return true
      case .taken: throw ArchiveError.fileRefused
      case .task(let task):
        pending?.task = WriteLog.Started(id: task)
        await log.setReplacement(pending, of: document.id)
      }
    }
    guard let task = pending?.task else { return false }
    let state = try await finish(task) {
      try await api.isStored(checksums, in: id) ? .stored(id) : nil
    }
    switch state {
    case .stored, .duplicate(id): return true
    default: throw ArchiveError.fileRefused
    }
  }

  /// Deletes the Document; one that is gone already is no failure.
  func delete(_ id: Int) async throws {
    do {
      try await api.delete(id)
    } catch ArchiveError.notFound {}
    await log.forget(id)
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
