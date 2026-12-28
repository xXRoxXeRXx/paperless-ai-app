// swift-tools-version:5.9
import PackageDescription

// Only for `swift test`: Xcode compiles the same sources straight into the
// FileProviderExtension target (and a few of them into Runner).
let package = Package(
  name: "ArchiveCore",
  platforms: [.iOS(.v15), .macOS(.v13)],
  targets: [
    .target(name: "ArchiveCore"),
    .testTarget(name: "ArchiveCoreTests", dependencies: ["ArchiveCore"]),
  ]
)
