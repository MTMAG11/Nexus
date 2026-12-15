import Foundation
import NexusCore

/// The Schoology feed address is a secret, so it lives only in the login keychain.
@MainActor
enum Keychain {
    private static let store = CachedSecret(SecretStore(
        service: "com.nexusdesk.app",
        // A separate account keeps throwaway test data away from the real address.
        account: ProcessInfo.processInfo.environment["NEXUSDESK_HOME"] == nil ? "ical-feed-url" : "ical-feed-url-test",
        label: "Nexus Desk Schoology calendar address"))

    static func feedURL() throws -> String? { try store.read() }
    static func setFeedURL(_ value: String?) throws { try store.write(value) }
}
