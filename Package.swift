// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "NexusDesk",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "NexusCore", targets: ["NexusCore"]),
    ],
    targets: [
        .target(
            name: "NexusCore",
            resources: [.copy("Resources/ical.min.js"), .copy("Resources/ical.js-LICENSE.txt")]
        ),
        .executableTarget(name: "nexus-bridge", dependencies: ["NexusCore"], path: "Sources/NexusBridge"),
        .testTarget(name: "NexusCoreTests", dependencies: ["NexusCore"]),
    ]
)
