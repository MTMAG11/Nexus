// swift-tools-version: 5.10
import PackageDescription
let package = Package(
    name: "NexusPortable",
    platforms: [.macOS(.v14)],
    dependencies: [.package(url: "https://github.com/apple/swift-crypto.git", from: "3.0.0")],
    targets: [
        .systemLibrary(name: "CSQLite", providers: [.apt(["libsqlite3-dev"])]),
        .target(name: "NexusCore", dependencies: ["CSQLite", .product(name: "Crypto", package: "swift-crypto")], resources: [.copy("Resources/ical.min.js"), .copy("Resources/ical.js-LICENSE.txt")]),
        .testTarget(name: "NexusCoreTests", dependencies: ["NexusCore", .product(name: "Crypto", package: "swift-crypto")]),
    ]
)
