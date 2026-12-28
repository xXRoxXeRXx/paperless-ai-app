import Foundation
import Security

struct KeychainError: Error, Equatable {
  let status: OSStatus
}

/// The published Accounts, one Keychain item each. The app writes them, the
/// extension only reads.
struct FilesAccountStore {
  static let service = "io.github.xxroxxerxx.paperlessAi.files"

  let accessGroup: String?

  private func query(_ id: String?) -> [CFString: Any] {
    var query: [CFString: Any] = [
      kSecClass: kSecClassGenericPassword,
      kSecAttrService: Self.service,
    ]
    if let accessGroup { query[kSecAttrAccessGroup] = accessGroup }
    if let id { query[kSecAttrAccount] = id }
    return query
  }

  /// Nil when the app publishes no Account `id`.
  func read(_ id: String) throws -> FilesAccount? {
    var query = self.query(id)
    query[kSecReturnData] = true
    query[kSecMatchLimit] = kSecMatchLimitOne
    var found: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &found)
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess, let data = found as? Data else {
      throw KeychainError(status: status)
    }
    return try? JSONDecoder().decode(FilesAccount.self, from: data)
  }

  func write(_ account: FilesAccount) throws {
    let data = try JSONEncoder().encode(account)
    var status = SecItemUpdate(
      query(account.id) as CFDictionary, [kSecValueData: data] as CFDictionary)
    if status == errSecItemNotFound {
      var item = query(account.id)
      item[kSecValueData] = data
      // As the app's own record: readable for background work, and never
      // on another device or in a backup.
      item[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
      status = SecItemAdd(item as CFDictionary, nil)
    }
    guard status == errSecSuccess else { throw KeychainError(status: status) }
  }

  func ids() throws -> [String] {
    var query = self.query(nil)
    query[kSecReturnAttributes] = true
    query[kSecMatchLimit] = kSecMatchLimitAll
    var found: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &found)
    if status == errSecItemNotFound { return [] }
    guard status == errSecSuccess, let items = found as? [[CFString: Any]] else {
      throw KeychainError(status: status)
    }
    return items.compactMap { $0[kSecAttrAccount] as? String }
  }

  func delete(_ id: String) throws {
    let status = SecItemDelete(query(id) as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else {
      throw KeychainError(status: status)
    }
  }
}
