import Foundation
import Security

/// The Client Certificate of an Account (ADR 0007) as a TLS credential.
enum ClientIdentity {
  /// Nil when the file cannot be read with its password.
  static func credential(_ certificate: FilesAccount.Certificate) -> URLCredential? {
    guard let data = Data(base64Encoded: certificate.pkcs12) else { return nil }
    var options: [CFString: Any] = [kSecImportExportPassphrase: certificate.password]
    #if os(macOS)
      // Tests: never touch the login keychain.
      if #available(macOS 15.0, *) { options[kSecImportToMemoryOnly] = true }
    #endif
    var imported: CFArray?
    guard
      SecPKCS12Import(data as CFData, options as CFDictionary, &imported) == errSecSuccess,
      let first = (imported as? [[CFString: Any]])?.first,
      let identity = first[kSecImportItemIdentity]
    else { return nil }
    let chain = first[kSecImportItemCertChain] as? [SecCertificate] ?? []
    return URLCredential(
      // swiftlint:disable:next force_cast
      identity: identity as! SecIdentity,
      // The chain without the certificate itself.
      certificates: Array(chain.dropFirst()),
      persistence: .forSession)
  }
}
