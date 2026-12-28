import Foundation

/// What the Files app extension needs of one Account, as the app publishes
/// it (lib/features/file_locations/data/file_locations.dart). Holds the
/// Account's credentials: never print or log it.
struct FilesAccount: Codable, Equatable {
  struct Library: Codable, Equatable {
    let id: Int
    let name: String
  }

  /// What the Capabilities say about the folders.
  struct Rights: Codable, Equatable {
    let hasLibraries: Bool
    let libraries: [Library]
    let readsSavedViews: Bool
  }

  /// The names of the fixed folders, in the language of the app.
  struct Texts: Codable, Equatable {
    let allDocuments: String
    let libraries: String
    let savedViews: String
    let correspondents: String
    let documentTypes: String
    let tags: String
    let untitled: String
  }

  struct Certificate: Codable, Equatable {
    let pkcs12: String
    let password: String
  }

  enum InstanceType: String, Codable {
    case paperlessAi
    case paperlessNgx
  }

  /// The Account as the app's credential store writes it.
  struct Connection: Codable, Equatable {
    let url: String
    let apiKey: String
    let instanceType: InstanceType
    let proxyHeaders: [String: String]?
    let clientCertificate: Certificate?
  }

  let id: String

  /// The user and the host, below the app's name in the Files app.
  let name: String
  let account: Connection

  /// Nil while the app does not know: it knows only the active Account's.
  var rights: Rights?

  /// The ids of the pinned Documents, or nil as for `rights`.
  var pinned: [Int]?
  let texts: Texts

  /// This Account with what the app does not know now as it was last known.
  func keeping(_ earlier: FilesAccount?) -> FilesAccount {
    var merged = self
    merged.rights = rights ?? earlier?.rights
    merged.pinned = pinned ?? earlier?.pinned
    return merged
  }
}
