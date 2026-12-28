// What Apple's systems bring and the open Foundation on Windows, Android and Linux does not. Compiled only there: on a Mac or an iPhone this file is empty.
#if !canImport(Darwin)
import Crypto
import Foundation
import CQuickJS

/// Enough of JavaScriptCore for the calendar reader: ical.js is the same file everywhere, run by QuickJS here.
final class JSContext {
    final class Value {
        private let text: String?, script: String, name: String
        init(text: String? = nil, script: String = "", name: String = "") { self.text = text; self.script = script; self.name = name }
        var isString: Bool { text != nil }
        func toString() -> String! { text }
        func call(withArguments a: [Any]) -> Value? {
            guard a.count == 3, let t = a[0] as? String, let from = a[1] as? Double, let to = a[2] as? Double, let p = nexus_js_call(script, name, t, from, to) else { return nil }
            defer { nexus_js_free(p) }
            return Value(text: String(cString: p))
        }
    }
    private var script = ""
    var exception: Value? { nil }                 // a script that failed gives no text, which the reader treats the same
    init?() {}
    func evaluateScript(_ s: String) { script += s + "\n;\n" }
    func objectForKeyedSubscript(_ key: String) -> Value? { Value(script: script, name: key) }
}

// PBKDF2-HMAC-SHA256 as RFC 8018 has it, under the name CommonCrypto gives it, so that a backup made on a Mac opens here.
let kCCPBKDF2 = 2, kCCPRFHmacAlgSHA256 = 3, kCCSuccess: Int32 = 0
typealias CCPBKDFAlgorithm = UInt32
typealias CCPseudoRandomAlgorithm = UInt32
func CCKeyDerivationPBKDF(_ a: UInt32, _ password: String, _ n: Int, _ salt: UnsafePointer<UInt8>?, _ saltCount: Int, _ prf: UInt32, _ rounds: UInt32, _ out: inout [UInt8], _ count: Int) -> Int32 {
    var first = HMAC<SHA256>(key: SymmetricKey(data: Data(password.utf8))); let keyed = first       // the key is worked in once, not once a round
    let salt = Data(UnsafeBufferPointer(start: salt, count: saltCount)); var made: [UInt8] = [], block: UInt32 = 1
    while made.count < count {
        first = keyed; first.update(data: salt); withUnsafeBytes(of: block.bigEndian) { first.update(bufferPointer: $0) }
        var u = Array(first.finalize()), t = u
        for _ in 1..<max(1, rounds) { var h = keyed; h.update(data: u); h.finalize().withUnsafeBytes { p in for i in 0..<32 { u[i] = p[i]; t[i] ^= p[i] } } }
        made += t; block += 1
    }
    out = Array(made.prefix(count)); return 0
}

/// Only Apple has a coordinator. The files of an exchange are written whole and put in place in one step anyway.
final class NSFileCoordinator {
    struct Reading: OptionSet { var rawValue: Int; static let withoutChanges = Reading(rawValue: 1), immediatelyAvailableMetadataOnly = Reading(rawValue: 2) }
    struct Writing: OptionSet { var rawValue: Int; static let forReplacing = Writing(rawValue: 1), forDeleting = Writing(rawValue: 2) }
    func coordinate(readingItemAt u: URL, options: Reading = [], error: inout NSError?, byAccessor f: (URL) -> Void) { f(u) }
    func coordinate(writingItemAt u: URL, options: Writing = [], error: inout NSError?, byAccessor f: (URL) -> Void) { f(u) }
    func cancel() {}
}
/// App groups are Apple's. A widget on another platform reads the app's own folder.
extension FileManager { func containerURL(forSecurityApplicationGroupIdentifier g: String) -> URL? { nil } }

final class RelativeDateTimeFormatter {
    enum UnitsStyle { case full, spellOut, short, abbreviated }
    var unitsStyle = UnitsStyle.full
    func localizedString(for d: Date, relativeTo r: Date) -> String {
        let s = d.timeIntervalSince(r), n = abs(s), (v, u) = n < 60 ? (n, "sec.") : n < 3600 ? (n / 60, "min.") : n < 86400 ? (n / 3600, "hr.") : (n / 86400, Int(n / 86400) == 1 ? "day" : "days")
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

/// The open platforms shrink a picture themselves (WIC on Windows, ImageDecoder on Android), which also drops what the camera noted, and hand over the small one.
public enum PictureIntake {
    public enum Refused: Error, Equatable { case notAPicture, full }
    static let most = 2_000_000
    public static func dataURL(from raw: Data) -> String? {
        guard raw.count < most else { return nil }
        let kind: String
        if raw.starts(with: Array("GIF8".utf8)) { kind = "gif" } else if raw.starts(with: [0xFF, 0xD8, 0xFF]) { kind = "jpeg" } else if raw.starts(with: [0x89, 0x50, 0x4E, 0x47]) { kind = "png" } else { return nil }
        return "data:image/\(kind);base64," + raw.base64EncodedString()
    }
    public static func keep(_ raw: Data, in folder: URL = AssetStore.assetsFolder, inUse: Set<String>) throws -> String {
        guard let u = dataURL(from: raw) else { throw Refused.notAPicture }
        var r = AssetStore.store(u, in: folder); if r == .full, AssetStore.makeRoom(for: u.utf8.count, in: folder, keeping: inUse) { r = AssetStore.store(u, in: folder) }
        switch r { case .stored, .already: return AssetStore.id(of: u); case .full: throw Refused.full; case .refused: throw Refused.notAPicture }
    }
}
#endif
