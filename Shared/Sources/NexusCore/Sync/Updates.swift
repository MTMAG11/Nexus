#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A newer version, as the owner's Mac signed it. The service passes it on and is not believed: a list without the right signature is no list (docs/updates.md).
public struct Release: Codable, Equatable, Sendable {
    public var product: String, channel: String, version: String, build: Int, url: String, sha256: String, size: Int
    public var notes: [String]?
    /// The lowest system it runs on, such as "14.0".
    public var needs: String?
    public init(product: String, channel: String, version: String, build: Int, url: String, sha256: String, size: Int, notes: [String]? = nil, needs: String? = nil) { self.product = product; self.channel = channel; self.version = version; self.build = build; self.url = url; self.sha256 = sha256; self.size = size; self.notes = notes; self.needs = needs }
}

/// What this device keeps about updates, in a file of its own (`updates.json`). None of it is shared with other devices.
public struct UpdateBook: Codable, Equatable, Sendable {
    /// Drawn once and told to nobody: a version given to a tenth of everybody first is taken by the numbers below 10.
    public var lot = Int.random(in: 0..<100)
    public var automatic = true, beta = false, checked: Date?, release: Release?
    /// This very version was taken back.
    public var isHeld = false
    public init() {}
    public static func file(_ home: URL) -> URL { home.appendingPathComponent("updates.json") }
    public static func read(_ home: URL) -> UpdateBook { (try? JSONDecoder().decode(UpdateBook.self, from: Data(contentsOf: file(home)))) ?? { let new = UpdateBook(); try? new.save(home); return new }() }
    public func save(_ home: URL) throws { try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true); try JSONEncoder().encode(self).write(to: Self.file(home), options: .atomic) }
    /// Once a day is enough.
    public func isDue(_ now: Date = Date()) -> Bool { automatic && (checked.map { now.timeIntervalSince($0) > 20 * 3600 || $0 > now } ?? true) }
}

public enum Updates {
    /// The public half of the key releases are signed with, in Base64. Empty until the owner made one: then nothing looks for updates.
    public static let key = ""
    /// The built-in key, or another while a test service is used. A test key never works with the real service.
    public static func key(for s: NexusService?) -> String {
        guard key.isEmpty || s?.base != NexusService()?.base, let t = ProcessInfo.processInfo.environment["NEXUS_RELEASE_KEY"], !t.isEmpty else { return key }; return t
    }

    /// Reads a signed list: the signature first, then what it says.
    public static func read(_ text: String, signature: String, key: String) throws -> Release {
        guard let k = Data(base64Encoded: key), k.count == 32, let s = Data(base64Encoded: signature), let pub = try? Curve25519.Signing.PublicKey(rawRepresentation: k), pub.isValidSignature(s, for: Data(text.utf8)) else { throw StoreError("The list of updates is not signed by Nexus, so nothing was taken from it.") }
        struct Form: Decodable { var format: String }; let d = Data(text.utf8)
        guard (try? JSONDecoder().decode(Form.self, from: d))?.format == "nexus-release", let r = try? JSONDecoder().decode(Release.self, from: d), let u = URL(string: r.url), u.scheme == "https" || u.scheme == "http" && ["localhost", "127.0.0.1"].contains(u.host ?? ""),
              r.sha256.count == 64, r.sha256.allSatisfy({ $0.isHexDigit }), (1...600_000_000).contains(r.size), r.build > 0 else { throw StoreError("The list of updates cannot be read by this version.") }
        return r
    }
    /// The version to offer out of an answer of the service, if any: for this product, newer than this one, for this system, and this device's turn. An older one is never offered, so nobody can be sent back.
    public static func find(in a: JSONValue, product: String, build: Int, system: String, lot: Int, beta: Bool, key: String) throws -> (release: Release?, isHeld: Bool) {
        let held = (a["held"]?.list ?? []).contains { ($0["build"]?.amount ?? $0.amount) == Double(build) }
        // The newest first; while that one goes to a part of the devices only, the one before it is still there for the rest.
        for l in [a["latest"], a["before"]].compactMap({ $0 }) {
            guard let text = l["manifest"]?.text, let sign = l["signature"]?.text else { continue }
            let r = try read(text, signature: sign, key: key)
            guard r.product == product, r.channel == "stable" || beta && r.channel == "beta" else { throw StoreError("The list of updates is for another program.") }
            if let n = r.needs, system.compare(n, options: .numeric) == .orderedAscending { continue }
            if r.build > build, held || Double(lot) < l["rollout"]?.amount ?? 0 { return (r, held) }
        }
        return (nil, held)
    }
    /// Asks the service. It learns which product and channel is asked about and nothing else.
    public static func check(at s: NexusService, product: String, build: Int, system: String, home: URL) async throws -> UpdateBook {
        var b = UpdateBook.read(home); let a = try await s.ask("GET", "/v1/updates/\(product)/\(b.beta ? "beta" : "stable")")
        (b.release, b.isHeld) = try find(in: a, product: product, build: build, system: system, lot: b.lot, beta: b.beta, key: key(for: s)); b.checked = Date(); try b.save(home); return b
    }

    static func isWhole(_ u: URL, _ r: Release) -> Bool {
        guard (try? FileManager.default.attributesOfItem(atPath: u.path)[.size] as? NSNumber)?.intValue == r.size, let f = try? FileHandle(forReadingFrom: u) else { return false }; defer { try? f.close() }
        var h = SHA256(); while let d = try? f.read(upToCount: 1 << 20), !d.isEmpty { h.update(data: d) }
        return h.finalize().map { String(format: "%02x", $0) }.joined() == r.sha256.lowercased()
    }
    /// Loads the file into `folder` and hands it over only when it is, to the last byte, the one that was signed. What an earlier update left there goes.
    public static func load(_ r: Release, to folder: URL) async throws -> URL {
        guard let from = URL(string: r.url) else { throw StoreError("That is not an address.") }
        let name = String(from.lastPathComponent.filter { $0.isASCII && ($0.isLetter || $0.isNumber || ".-_".contains($0)) }.drop { $0 == "." }), file = folder.appendingPathComponent(name.isEmpty ? "Nexus-update" : name), fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true); if isWhole(file, r) { return file }
        for old in (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] { try? fm.removeItem(at: old) }
        let s = URLSession(configuration: .ephemeral); defer { s.finishTasksAndInvalidate() }; let part = folder.appendingPathComponent(".part")
        let code: Int = try await withCheckedThrowingContinuation { done in
            s.downloadTask(with: URLRequest(url: from, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)) { u, a, _ in
                guard let u, let a = a as? HTTPURLResponse else { return done.resume(throwing: StoreError("The update could not be downloaded. Check the connection and try again.")) }      // the file is gone when this returns
                do { try fm.moveItem(at: u, to: part); done.resume(returning: a.statusCode) } catch { done.resume(throwing: error) }
            }.resume()
        }
        guard code == 200, isWhole(part, r) else { try? fm.removeItem(at: part); throw StoreError(code == 200 ? "The file that arrived is not the one Nexus signed. It was thrown away." : "The update could not be downloaded. Try again later.") }
        try fm.moveItem(at: part, to: file); return file
    }
}

/// Something the people who make Nexus want everybody to know, such as sync being down for an hour.
public struct ServiceNotice: Codable, Equatable, Identifiable, Sendable {
    public var id: String, level: String, title: String, text: String
    public static func now(at s: NexusService, product: String) async throws -> [ServiceNotice] {
        try await s.ask("GET", "/v1/status")["notices"]?.list.compactMap { n in
            let on = n["products"]?.list.compactMap(\.text) ?? []; guard on.isEmpty || on.contains(product), let t = n["title"]?.text else { return nil }
            return ServiceNotice(id: n["id"]?.text ?? n["id"]?.amount.map { String(Int($0)) } ?? t, level: n["level"]?.text ?? "info", title: String(t.prefix(120)), text: String((n["text"]?.text ?? "").prefix(600)))
        } ?? []
    }
}
