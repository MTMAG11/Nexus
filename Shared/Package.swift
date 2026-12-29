// swift-tools-version: 5.10
import PackageDescription

// Everything that has no screen and no platform-specific transport: models, the calendar and schedule engines, recurrence, persistence, synchronisation
// rules, import and reconciliation. For macOS and iOS nothing but Apple's own frameworks is used. For Windows, Android and Linux the same sources are built
// with open replacements (docs/architecture.md, "The other platforms"). On a Mac those are left out unless NEXUS_PORTABLE is set, as it is when building for
// Android, so Xcode never fetches a package.
#if os(macOS)
let portable = Context.environment["NEXUS_PORTABLE"] == "1"
#else
let portable = true
#endif

let package = Package(
    name: "NexusShared",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [.library(name: "NexusCore", targets: ["NexusCore"])],
    targets: [
        .target(name: "NexusCore", resources: [.copy("Resources/ical.min.js"), .copy("Resources/ical.js-LICENSE.txt")]),
        // What a program in another language asks the core: whole screens, as JSON, over a plain C interface.
        .target(name: "NexusHost", dependencies: ["NexusCore"]),
        .testTarget(name: "NexusCoreTests", dependencies: ["NexusCore"]),
        .testTarget(name: "NexusHostTests", dependencies: ["NexusHost", "NexusCore"]),
    ]
)

if portable {
    package.dependencies = [
        .package(url: "https://github.com/apple/swift-crypto.git", exact: "5.4.0"),
        .package(url: "https://github.com/swiftlang/swift-toolchain-sqlite.git", exact: "1.0.13"),
    ]
    let crypto = Target.Dependency.product(name: "Crypto", package: "swift-crypto")
    let core = package.targets[0]
    core.dependencies = [crypto, .product(name: "SwiftToolchainCSQLite", package: "swift-toolchain-sqlite"), "CQuickJS"]
    core.resources = [.embedInCode("Resources/ical.min.js")]; core.exclude = ["Resources/ical.js-LICENSE.txt"]
    package.targets[2].dependencies.append(crypto)
    // quickjs-ng 0.19.0, one file, MIT (LICENSE beside it).
    package.targets.append(.target(name: "CQuickJS", exclude: ["LICENSE"], cSettings: [.unsafeFlags(["-w", "-O2"]), .define("_GNU_SOURCE")]))
    package.targets.append(.target(name: "CNexusJNI", cSettings: []))
    package.targets[1].dependencies.append("CNexusJNI")
    package.products.append(.library(name: "NexusHost", type: .dynamic, targets: ["NexusHost"]))
} else {
    // The moving artwork, and the one view that plays it on both the iPhone and the Mac. Made by Artwork/pack.py.
    package.targets.append(.target(name: "NexusArt", dependencies: ["NexusCore"], resources: [.copy("Art"), .copy("Type")]))
    package.targets.append(.testTarget(name: "NexusArtTests", dependencies: ["NexusArt"]))
    package.products.append(.library(name: "NexusArt", targets: ["NexusArt"]))
    // Only to look at the Windows app on a Mac (scripts/windows-app.sh).
    if Context.environment["NEXUS_ENGINE"] == "1" { package.products.append(.library(name: "NexusHost", type: .dynamic, targets: ["NexusHost"])) }
}
