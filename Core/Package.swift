// swift-tools-version: 5.9

import PackageDescription

let package = Package(
  name: "MoneyLogCore",
  platforms: [.iOS(.v17), .macOS(.v14)],
  products: [.library(name: "MoneyLogCore", targets: ["MoneyLogCore"])],
  targets: [
    // Use the target SDK or standard system paths, never host pkg-config paths when cross-compiling.
    .systemLibrary(name: "CSQLite", providers: [.apt(["libsqlite3-dev"])]),
    .target(name: "MoneyLogCore", dependencies: ["CSQLite"]),
    .testTarget(name: "MoneyLogCoreTests", dependencies: ["MoneyLogCore"]),
  ]
)
