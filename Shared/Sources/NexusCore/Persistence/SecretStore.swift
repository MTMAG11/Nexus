import Foundation
#if canImport(Security)
import Security

/// The Security calls, replaceable so failures can be tested.
public struct KeychainCalls {
    public var copy: (CFDictionary, UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus
    public var add: (CFDictionary) -> OSStatus
    public var update: (CFDictionary, CFDictionary) -> OSStatus
    public var delete: (CFDictionary) -> OSStatus

    public static let system = KeychainCalls(
        copy: { SecItemCopyMatching($0, $1) },
        add: { SecItemAdd($0, nil) },
        update: { SecItemUpdate($0, $1) },
        delete: { SecItemDelete($0) })
}

/// One secret string in the login keychain.
public struct SecretStore {
    let service: String
    let account: String
    let label: String
    let calls: KeychainCalls

    public init(service: String, account: String, label: String, calls: KeychainCalls = .system) {
        self.service = service; self.account = account; self.label = label; self.calls = calls
    }

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }

    private func failure(_ action: String, _ status: OSStatus) -> StoreError {
        StoreError("The address could not be \(action) the keychain (error \(status)).")
    }

    /// Nil when nothing is stored; throws when the keychain refuses to say.
    public func read() throws -> String? {
        var request = query
        request[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = calls.copy(request as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw failure("read from", status) }
        return String(data: data, encoding: .utf8)
    }

    /// Updates in place so a failure leaves the previous value untouched. Nil removes it.
    public func write(_ value: String?) throws {
        guard let value else {
            let status = calls.delete(query as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else { throw failure("removed from", status) }
            return
        }
        let change = [kSecValueData as String: Data(value.utf8)]
        var status = calls.update(query as CFDictionary, change as CFDictionary)
        if status == errSecItemNotFound {
            var item = query.merging(change) { _, new in new }
            item[kSecAttrLabel as String] = label
            item[kSecAttrSynchronizable as String] = false
            item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            status = calls.add(item as CFDictionary)
        }
        guard status == errSecSuccess else { throw failure("saved to", status) }
    }
}
#endif

/// Asks the keychain once and remembers the answer, because each read can prompt the person.
/// A refused read is not remembered, so it can be allowed later.
public final class CachedSecret {
    private let store: SecretStore
    private var known: String??

    public init(_ store: SecretStore) { self.store = store }

    public func read() throws -> String? {
        if let known { return known }
        let value = try store.read()
        known = .some(value)
        return value
    }

    /// The remembered value changes only once the keychain has accepted the new one.
    public func write(_ value: String?) throws {
        try store.write(value)
        known = .some(value)
    }
}
