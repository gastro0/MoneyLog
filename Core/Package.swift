// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "MoneyLogCore",
  platforms: [.iOS(.v17), .macOS(.v14)],
  products: [.library(name: "MoneyLogCore", targets: ["MoneyLogCore"])],
  targets: [
    .systemLibrary(name: "CSQLite", pkgConfig: "sqlite3", providers: [.apt(["libsqlite3-dev"])]),
    .target(name: "MoneyLogCore", dependencies: ["CSQLite"]),
    .testTarget(name: "MoneyLogCoreTests", dependencies: ["MoneyLogCore"]),
  ]
)
