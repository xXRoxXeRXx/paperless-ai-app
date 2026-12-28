import Foundation

/// What the Files app extension needs of one Account, as the app publishes
/// it (lib/features/file_locations/data/file_locations.dart). Holds the
/// Account's credentials: never print or log it.
struct FilesAccount: Codable, Equatable {
  struct Library: Codable, Equatable {
    let id: Int
    let name: String
  }

  /// What the Capabilities say about the folders and about changes. The
  /// Instance has the last word.
  struct Rights: Codable, Equatable {
    var hasLibraries = false
    var libraries: [Library] = []
    var readsSavedViews = false
    var uploads = false
    var edits = false
    var deletes = false
    /// Whether the Instance keeps the file before when it gets a new one.
    var storesVersions = false
    /// The Libraries the user may change.
    var writableLibraries: [Int] = []
    /// The Library uploads go to; nil for the Instance's default one.
    var uploadLibrary: Int?

    func writes(to library: Int?) -> Bool {
      guard hasLibraries else { return true }
      guard let library else { return !writableLibraries.isEmpty }
      return writableLibraries.contains(library)
    }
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

  /// The items of the pinned Documents (`EntryId`): once each, in All
  /// documents, not in every folder that shows them.
  var pinnedItems: [String] { (pinned ?? []).map { "all/doc/\($0)" } }
  let texts: Texts

  /// This Account with what the app does not know now as it was last known.
  func keeping(_ earlier: FilesAccount?) -> FilesAccount {
    var merged = self
    merged.rights = rights ?? earlier?.rights
    merged.pinned = pinned ?? earlier?.pinned
    return merged
  }
}
