// swift-tools-version: 5.10
import PackageDescription

// Everything that has no screen and no platform-specific transport: models, the calendar and schedule engines,
// recurrence, persistence, synchronisation rules, import and reconciliation. Written for macOS today and kept free of
// anything that would stop it compiling for iOS, iPadOS and widgets later.
let package = Package(
    name: "NexusShared",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "NexusCore", targets: ["NexusCore"]),
        .library(name: "NexusArt", targets: ["NexusArt"]),
    ],
    targets: [
        .target(
            name: "NexusCore",
            resources: [.copy("Resources/ical.min.js"), .copy("Resources/ical.js-LICENSE.txt")]
        ),
        // The moving artwork, and the one view that plays it on both the iPhone and the Mac. Made by Artwork/pack.py.
        .target(name: "NexusArt", dependencies: ["NexusCore"], resources: [.copy("Art")]),
        .testTarget(name: "NexusCoreTests", dependencies: ["NexusCore"]),
        .testTarget(name: "NexusArtTests", dependencies: ["NexusArt"]),
    ]
)
