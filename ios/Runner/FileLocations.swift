import FileProvider
import Flutter

/// The app's side of the locations in the Files app (ADR 0012): publishes
/// the Accounts for the FileProviderExtension and keeps one location each.
/// Paired with `DeviceFileLocations` in
/// lib/features/file_locations/data/file_locations.dart.
enum FileLocations {
  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "paperless_ai/file_locations", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard #available(iOS 16.0, *) else {
        result(nil)
        return
      }
      switch (call.method, call.arguments as? String) {
      case ("publish", let accounts?):
        answer(result) { try await publish(Data(accounts.utf8)) }
      case ("changed", let id?):
        answer(result) { try await signal(id) }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func answer(
    _ result: @escaping FlutterResult, _ work: @escaping () async throws -> Void
  ) {
    Task { @MainActor in
      do {
        try await work()
        result(nil)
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

    let domains = try await NSFileProviderManager.domains()
    for domain in domains where !wanted.contains(domain.identifier.rawValue) {
      try await NSFileProviderManager.remove(domain, mode: .removeAll)
      if let file = FilesShared.snapshotFile(of: domain.identifier.rawValue) {
        try? FileManager.default.removeItem(at: file)
      }
    }

    for account in accounts {
      let earlier = try store.read(account.id)
      let account = account.keeping(earlier)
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
  }

  /// Something changed in the archive of the Account `id`: the system asks
  /// the extension what.
  @available(iOS 16.0, *)
  private static func signal(_ id: String) async throws {
    let domains = try await NSFileProviderManager.domains()
    guard let domain = domains.first(where: { $0.identifier.rawValue == id }) else { return }
    try await NSFileProviderManager(for: domain)?.signalEnumerator(for: .workingSet)
  }

  @available(iOS 16.0, *)
  private static func domain(_ id: String, _ name: String) -> NSFileProviderDomain {
    NSFileProviderDomain(
      identifier: NSFileProviderDomainIdentifier(rawValue: id), displayName: name)
  }
}
