import Foundation
import NexusCore

/// Where iCloud will go. Not built: it needs a CloudKit container in the owner's Apple account and a signed app, neither of which exists yet. The
/// exchange above does not change; only this file and a switch in settings will. `isAvailable` stays false so no screen offers it.
struct CloudTransport: SyncTransport {
    static let isAvailable = false
    func names() async throws -> [String] { throw StoreError("iCloud is not set up in this version.") }
    func read(_ name: String) async throws -> Data { throw StoreError("iCloud is not set up in this version.") }
    func write(_ name: String, _ data: Data) async throws { throw StoreError("iCloud is not set up in this version.") }
    func remove(_ name: String) async throws { throw StoreError("iCloud is not set up in this version.") }
}
