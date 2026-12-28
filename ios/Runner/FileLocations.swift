import FileProvider
import Flutter

/// The app's side of the locations in the Files app (ADR 0012): publishes
/// the Accounts for the FileProviderExtension and keeps one location each.
/// Paired with `DeviceFileLocations` in
/// lib/features/file_locations/data/file_locations.dart.
enum FileLocations {
  private static var channel: FlutterMethodChannel?

  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "paperless_ai/file_locations", binaryMessenger: messenger)
    self.channel = channel
    // The extension has changed something: Dart takes the changes.
    CFNotificationCenterAddObserver(
      CFNotificationCenterGetDarwinNotifyCenter(), nil,
      { _, _, _, _, _ in
        DispatchQueue.main.async {
          FileLocations.channel?.invokeMethod("archiveChanged", arguments: nil)
        }
      }, FilesShared.changeNotification as CFString, nil, .deliverImmediately)
    channel.setMethodCallHandler { call, result in
      guard #available(iOS 16.0, *) else {
        result(nil)
        return
      }
      switch (call.method, call.arguments as? String) {
      case ("publish", let accounts?):
        answer(result) {
          try await publish(Data(accounts.utf8))
          return nil
        }
      case ("changed", let id?):
        answer(result) {
          try await signal(id)
          return nil
        }
      case ("waiting", let id?):
        answer(result) { try await waiting(id) }
      case ("takeChanges", _):
        answer(result) { try await takeChanges() }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func answer(
    _ result: @escaping FlutterResult, _ work: @escaping () async throws -> Any?
  ) {
    Task { @MainActor in
      do {
        result(try await work())
      } catch {
        // Domain and code only: neither names an Account nor its Instance.
        let error = error as NSError
        result(
          FlutterError(code: "failed", message: "\(error.domain) \(error.code)", details: nil))
      }
    }
  }

  /// `json` holds every Account that gets a location; the locations and
  /// published credentials of all others go, also those of an earlier
  /// install, which the Keychain keeps.
  @available(iOS 16.0, *)
  private static func publish(_ json: Data) async throws {
    let store = FilesAccountStore(accessGroup: FilesShared.keychainGroup)
    let accounts = try JSONDecoder().decode([FilesAccount].self, from: json).filter {
      // One whose certificate the extension could not read gets none.
      $0.account.clientCertificate.map { ClientIdentity.credential($0) != nil } ?? true
    }
    let wanted = Set(accounts.map(\.id))
    for id in try store.ids() where !wanted.contains(id) { try store.delete(id) }

    // One that fails keeps no other from being removed or added.
    var failure: Error?
    let domains = try await NSFileProviderManager.domains()
    for domain in domains where !wanted.contains(domain.identifier.rawValue) {
      do {
        try await NSFileProviderManager.remove(domain, mode: .removeAll)
      } catch {
        failure = error
        continue
      }
      if let directory = FilesShared.directory(of: domain.identifier.rawValue) {
        try? FileManager.default.removeItem(at: directory)
      }
    }

    try? FilesShared.excludeFromBackup()
    for account in accounts {
      do {
        try await publish(account, existing: domains, store)
      } catch {
        failure = error
      }
    }
    if let failure { throw failure }
  }

  @available(iOS 16.0, *)
  private static func publish(
    _ published: FilesAccount, existing domains: [NSFileProviderDomain],
    _ store: FilesAccountStore
  ) async throws {
    let earlier = try store.read(published.id)
    let account = published.keeping(earlier)
    if account != earlier { try store.write(account) }
    let existing = domains.first { $0.identifier.rawValue == account.id }
    if existing?.displayName != account.name {
      try await NSFileProviderManager.add(domain(account.id, account.name))
    }
    if account.account != earlier?.account, existing != nil {
      try? await NSFileProviderManager(for: domain(account.id, account.name))?
        .signalErrorResolved(NSFileProviderError(.notAuthenticated))
    }
    // What others changed on the Instance shows up at the latest here.
    try? await signal(account.id)
  }

  /// Something changed in the archive of the Account `id`: the system asks
  /// the extension what.
  @available(iOS 16.0, *)
  private static func signal(_ id: String) async throws {
    let domains = try await NSFileProviderManager.domains()
    guard let domain = domains.first(where: { $0.identifier.rawValue == id }) else { return }
    guard let manager = NSFileProviderManager(for: domain) else { return }
    try await manager.signalEnumerator(for: .workingSet)
    await downloadPinned(id, manager)
  }

  @MainActor private static var downloads: [String: Task<Void, Never>] = [:]

  /// Has the system download the pinned Documents of the Account `id`. iOS
  /// keeps no file for good, so this asks again each time. A Document it
  /// does not know yet is asked for a little later.
  @available(iOS 16.0, *)
  @MainActor
  private static func downloadPinned(_ id: String, _ manager: NSFileProviderManager) {
    downloads[id]?.cancel()
    downloads[id] = Task {
      let store = FilesAccountStore(accessGroup: FilesShared.keychainGroup)
      var missing = (try? store.read(id))?.pinnedItems ?? []
      for seconds in [1, 5, 20, 60] as [UInt64] where !missing.isEmpty {
        do {
          try await Task.sleep(nanoseconds: seconds * 1_000_000_000)
        } catch {
          return
        }
        var failed: [String] = []
        for item in missing {
          let isKnown = await requestDownload(item, manager)
          if !isKnown { failed.append(item) }
        }
        missing = failed
      }
    }
  }

  @available(iOS 16.0, *)
  private static func requestDownload(_ item: String, _ manager: NSFileProviderManager) async
    -> Bool
  {
    await withCheckedContinuation { continuation in
      manager.requestDownloadForItem(withIdentifier: NSFileProviderItemIdentifier(item)) {
        continuation.resume(returning: $0 == nil)
      }
    }
  }

  /// How many files of the Account `id` still wait to be sent. They would go
  /// with its location.
  @available(iOS 16.0, *)
  private static func waiting(_ id: String) async throws -> Int {
    let domains = try await NSFileProviderManager.domains()
    guard let domain = domains.first(where: { $0.identifier.rawValue == id }),
      let manager = NSFileProviderManager(for: domain)
    else { return 0 }
    return try await withCheckedThrowingContinuation { continuation in
      PendingItems(manager.enumeratorForPendingItems()) { continuation.resume(with: $0) }.start()
    }
  }

  /// What was changed through the Files app since the last call.
  @available(iOS 16.0, *)
  private static func takeChanges() async throws -> [[String: Any]] {
    try await NSFileProviderManager.domains().flatMap { domain in
      let id = domain.identifier.rawValue
      return ArchiveChange.take(from: FilesShared.directory(of: id)).map {
        ["account": id, "document": $0.documentId, "kind": $0.kind.rawValue]
      }
    }
  }

  @available(iOS 16.0, *)
  private static func domain(_ id: String, _ name: String) -> NSFileProviderDomain {
    NSFileProviderDomain(
      identifier: NSFileProviderDomainIdentifier(rawValue: id), displayName: name)
  }
}

/// Counts the items the system has not brought to the Instance yet.
@available(iOS 16.0, *)
private final class PendingItems: NSObject, NSFileProviderEnumerationObserver {
  private let enumerator: NSFileProviderEnumerator
  private let done: (Result<Int, Error>) -> Void

  /// Itself, until the enumeration has ended.
  private var keep: PendingItems?
  private var count = 0

  init(_ enumerator: NSFileProviderEnumerator, done: @escaping (Result<Int, Error>) -> Void) {
    self.enumerator = enumerator
    self.done = done
  }

  func start() {
    keep = self
    enumerator.enumerateItems(
      for: self, startingAt: NSFileProviderPage(NSFileProviderPage.initialPageSortedByName as Data))
  }

  func didEnumerate(_ items: [NSFileProviderItem]) { count += items.count }

  func finishEnumerating(upTo nextPage: NSFileProviderPage?) {
    if let nextPage {
      enumerator.enumerateItems(for: self, startingAt: nextPage)
    } else {
      done(.success(count))
      keep = nil
    }
  }

  func finishEnumeratingWithError(_ error: Error) {
    done(.failure(error))
    keep = nil
  }
}
