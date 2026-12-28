#if canImport(Darwin)
import Foundation
import XCTest
@testable import NexusCore

/// The Mac app takes in what the extension's bridge leaves when it is left, not at the next look.
@MainActor final class FolderNewsTests: XCTestCase {
    private final class Ear { var heard = 0 }
    private func place() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("watch-" + UUID().uuidString, isDirectory: true) }
    private func until(_ seconds: Double = 5, _ done: () -> Bool) async -> Bool {
        let end = Date().addingTimeInterval(seconds); while Date() < end { if done() { return true }; try? await Task.sleep(for: .milliseconds(20)) }; return done()
    }

    func testEverythingTheBridgeLeavesIsHeard() async throws {
        let home = place(); defer { try? FileManager.default.removeItem(at: home) }
        let inbox = home.appendingPathComponent("Inbox", isDirectory: true), ear = Ear()
        let watch = FolderNews(Inbox.folders(inbox)) { ear.heard += 1 }
        XCTAssertTrue(watch.isWatchingAll)
        for (i, f) in Inbox.folders(inbox).enumerated() {
            let before = ear.heard
            try Data("{}".utf8).write(to: f.appendingPathComponent("\(i).json"), options: .atomic)
            let h = await until { ear.heard > before }; XCTAssertTrue(h, "nothing heard from \(f.lastPathComponent)")
        }
    }
    func testABurstIsOnePieceOfNewsAndSilenceIsSilence() async throws {
        let home = place(); defer { try? FileManager.default.removeItem(at: home) }
        let ear = Ear(), watch = FolderNews([home]) { ear.heard += 1 }
        for i in 0..<50 { try Data("x".utf8).write(to: home.appendingPathComponent("\(i)")) }
        do { let ok = await until { ear.heard > 0 }; XCTAssertTrue(ok) }; try await Task.sleep(for: .milliseconds(300))
        let n = ear.heard; XCTAssertTrue(n <= 5)
        try await Task.sleep(for: .milliseconds(400)); XCTAssertTrue(ear.heard == n); _ = watch
    }
    /// Unlinking clears the folder; the next link must be heard again.
    func testAFolderThatIsReplacedIsWatchedAgain() async throws {
        let home = place(); defer { try? FileManager.default.removeItem(at: home) }
        let sync = home.appendingPathComponent("Sync", isDirectory: true), ear = Ear(), watch = FolderNews([sync]) { ear.heard += 1 }
        try FileManager.default.removeItem(at: sync)
        do { let ok = await until { ear.heard > 0 }; XCTAssertTrue(ok) }; do { let ok = await until { watch.isWatchingAll && FileManager.default.fileExists(atPath: sync.path) }; XCTAssertTrue(ok) }
        try await Task.sleep(for: .milliseconds(200)); let n = ear.heard
        try Data("x".utf8).write(to: sync.appendingPathComponent("a.json"), options: .atomic)
        do { let ok = await until { ear.heard > n }; XCTAssertTrue(ok) }
    }
}
#endif
