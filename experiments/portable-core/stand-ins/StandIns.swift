import Crypto
import Foundation

// What each platform would have to bring itself. Every one refuses openly: none pretends to work.

/// Windows: Credential Manager. Android: the Keystore. Linux: the Secret Service.
public struct SecretStore {
    public init(service: String, account: String, label: String) {}
    public func read() throws -> String? { throw StoreError("No secret store on this platform yet.") }
    public func write(_ value: String?) throws { throw StoreError("No secret store on this platform yet.") }
}
public final class CachedSecret {
    public init(_ store: SecretStore) {}
    public func read() throws -> String? { throw StoreError("No secret store on this platform yet.") }
    public func write(_ value: String?) throws { throw StoreError("No secret store on this platform yet.") }
}

/// Shrinking pictures: WIC on Windows, ImageDecoder on Android.
public enum PictureIntake {
    public enum Refused: Error, Equatable { case notAPicture, full }
    public static func dataURL(from raw: Data) -> String? { nil }
    public static func keep(_ raw: Data, in folder: URL = AssetStore.assetsFolder, inUse: Set<String>) throws -> String { throw Refused.notAPicture }
}

/// ical.js needs an engine: WebView2's or Android's WebView, or a small one such as QuickJS. Without one the reader says that it could not be loaded.
final class JSContext {
    final class Value { var isString: Bool { false }; func toString() -> String! { nil }; func call(withArguments a: [Any]) -> Value? { nil } }
    var exception: Value? { nil }
    init?() { nil }
    @discardableResult func evaluateScript(_ s: String) -> Value? { nil }
    func objectForKeyedSubscript(_ key: String) -> Value? { nil }
}

// PBKDF2-HMAC-SHA256 as RFC 8018 has it, under the name CommonCrypto gives it, so that a backup made on a Mac opens here.
let kCCPBKDF2 = 2, kCCPRFHmacAlgSHA256 = 3, kCCSuccess: Int32 = 0
typealias CCPBKDFAlgorithm = UInt32
typealias CCPseudoRandomAlgorithm = UInt32
func CCKeyDerivationPBKDF(_ a: UInt32, _ password: String, _ n: Int, _ salt: UnsafePointer<UInt8>?, _ saltCount: Int, _ prf: UInt32, _ rounds: UInt32, _ out: inout [UInt8], _ count: Int) -> Int32 {
    let key = SymmetricKey(data: Data(password.utf8)), salt = Data(UnsafeBufferPointer(start: salt, count: saltCount)); var made: [UInt8] = [], block: UInt32 = 1
    while made.count < count {
        var u = Array(HMAC<SHA256>.authenticationCode(for: salt + withUnsafeBytes(of: block.bigEndian) { Data($0) }, using: key)), t = u
        for _ in 1..<max(1, rounds) { u = Array(HMAC<SHA256>.authenticationCode(for: u, using: key)); for i in t.indices { t[i] ^= u[i] } }
        made += t; block += 1
    }
    out = Array(made.prefix(count)); return 0
}

#if !canImport(Darwin)
/// Other platforms have no coordinator; the files are written whole and exchanged in one step anyway.
final class NSFileCoordinator {
    struct Reading: OptionSet { var rawValue: Int; static let withoutChanges = Reading(rawValue: 1), immediatelyAvailableMetadataOnly = Reading(rawValue: 2) }
    struct Writing: OptionSet { var rawValue: Int; static let forReplacing = Writing(rawValue: 1), forDeleting = Writing(rawValue: 2) }
    func coordinate(readingItemAt u: URL, options: Reading = [], error: inout NSError?, byAccessor f: (URL) -> Void) { f(u) }
    func coordinate(writingItemAt u: URL, options: Writing = [], error: inout NSError?, byAccessor f: (URL) -> Void) { f(u) }
    func cancel() {}
}
func autoreleasepool<T>(invoking body: () throws -> T) rethrows -> T { try body() }
/// App groups are Apple's. A widget on another platform reads the app's own folder.
extension FileManager { func containerURL(forSecurityApplicationGroupIdentifier g: String) -> URL? { nil } }
/// Not in the open Foundation; each platform has its own.
final class RelativeDateTimeFormatter {
    enum UnitsStyle { case full, spellOut, short, abbreviated }
    var unitsStyle = UnitsStyle.full
    func localizedString(for d: Date, relativeTo r: Date) -> String {
        let s = d.timeIntervalSince(r), n = abs(s), (v, u) = n < 3600 ? (n / 60, "min") : n < 86400 ? (n / 3600, "hr") : (n / 86400, "days")
        return s < 0 ? "\(Int(v)) \(u) ago" : "in \(Int(v)) \(u)"
    }
}
/// An enumeration in Glibc, a number everywhere else.
let SOCK_STREAM: Int32 = 1
/// Finds addresses in text: enough of Apple's detector for a Schoology link.
final class NSDataDetector {
    struct Match { var url: URL? }
    init(types: UInt64) throws {}
    func matches(in s: String, range: NSRange) -> [Match] {
        guard let r = try? NSRegularExpression(pattern: "https?://[^\\s<>\"]+") else { return [] }
        return r.matches(in: s, range: range).compactMap { Range($0.range, in: s).map { Match(url: URL(string: s[$0].trimmingCharacters(in: CharacterSet(charactersIn: ".,;)")))) } }
    }
}
extension NSTextCheckingResult.CheckingType { static let link = NSTextCheckingResult.CheckingType(rawValue: 1 << 5) }
#endif
