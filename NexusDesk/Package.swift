// swift-tools-version: 5.10
import PackageDescription

// The Mac-only layer: Chrome's native messaging transport and the host program Chrome launches. The app itself is the
// Xcode project (NexusDesk.xcodeproj); this package lets the bridge be built and tested from the command line.
let package = Package(
    name: "NexusDeskKit",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "NexusNativeMessaging", targets: ["NexusNativeMessaging"]),
    ],
    dependencies: [.package(path: "../Shared")],
    targets: [
        .target(name: "NexusNativeMessaging", dependencies: [.product(name: "NexusCore", package: "Shared")]),
        .executableTarget(name: "nexus-bridge", dependencies: ["NexusNativeMessaging"]),
        .testTarget(name: "NexusNativeMessagingTests", dependencies: ["NexusNativeMessaging", .product(name: "NexusCore", package: "Shared")]),
    ]
)
