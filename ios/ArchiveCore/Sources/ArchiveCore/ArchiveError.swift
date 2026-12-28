import Foundation

/// Why the Instance could not be asked, or what it refused. Carries no URL,
/// title or credential.
enum ArchiveError: Error, Equatable {
  /// Out of reach, too slow, or a server error: worth another try.
  case unreachable
  /// The API Key or API Token is not accepted, or the Account is gone.
  case notSignedIn
  case forbidden
  case notFound
  /// TLS failed: the certificate of the server or the Client Certificate.
  case certificate
  /// No answer of a supported Instance, such as a proxy's sign-in page.
  case notAnInstance
  case refused(status: Int)
  /// The Instance does not take the file.
  case fileRefused
  /// The list became shorter while it was read page by page.
  case listChanged
  /// Plain HTTP (ADR 0012), or a URL or certificate that cannot be used.
  case unsupportedConnection

  /// Whether the Instance answered that it does not do this, so that trying
  /// the same again is of no use.
  var isRefusal: Bool {
    switch self {
    case .forbidden, .notFound, .refused, .fileRefused: return true
    default: return false
    }
  }

  init(status: Int) {
    switch status {
    case 300..<400: self = .notAnInstance
    case 401: self = .notSignedIn
    case 403: self = .forbidden
    case 404: self = .notFound
    case 429, 500...: self = .unreachable
    default: self = .refused(status: status)
    }
  }

  init(_ error: URLError) {
    switch error.code {
    case .secureConnectionFailed, .serverCertificateHasBadDate, .serverCertificateUntrusted,
      .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid,
      .clientCertificateRejected, .clientCertificateRequired:
      self = .certificate
    default:
      self = .unreachable
    }
  }
}
