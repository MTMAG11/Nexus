import Foundation

/// Where a platform without Apple's keychain keeps what must not be in a file: Windows encrypts it for the signed-in user, Android with a key its Keystore never gives
/// out. Set once at the start. Without one, nothing secret can be kept, and that is said openly.
public enum HostSecrets {
    public struct Keeper { public var read: (String) throws -> String?, write: (String, String?) throws -> Void
        public init(read: @escaping (String) throws -> String?, write: @escaping (String, String?) throws -> Void) { self.read = read; self.write = write } }
    nonisolated(unsafe) public static var keeper: Keeper?
}

#if !canImport(Security)
/// One secret text, under the same names as on Apple's systems.
public struct SecretStore {
    private let name: String
    public init(service: String, account: String, label: String) { name = service + "." + account }
    private var keeper: HostSecrets.Keeper { get throws { guard let k = HostSecrets.keeper else { throw StoreError("There is no safe place for secrets on this device.") }; return k } }
    public func read() throws -> String? { try keeper.read(name) }
    public func write(_ value: String?) throws { try keeper.write(name, value) }
}
#endif
