import Foundation
import Security
import NexusCore

/// The Schoology feed address is a secret, so it lives only in the login keychain.
enum Keychain {
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.nexusdesk.app",
         // A separate account keeps throwaway test data away from the real address.
         kSecAttrAccount as String: ProcessInfo.processInfo.environment["NEXUSDESK_HOME"] == nil ? "ical-feed-url" : "ical-feed-url-test"]
    }

    static func feedURL() -> String? {
        var q = query
        q[kSecReturnData as String] = true
        var result: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func setFeedURL(_ value: String?) throws {
        SecItemDelete(query as CFDictionary)
        guard let value else { return }
        var q = query
        q[kSecValueData as String] = Data(value.utf8)
        q[kSecAttrLabel as String] = "Nexus Desk Schoology calendar address"
        let status = SecItemAdd(q as CFDictionary, nil)
        guard status == errSecSuccess else { throw StoreError("The address could not be saved to the keychain (\(status)).") }
    }
}
