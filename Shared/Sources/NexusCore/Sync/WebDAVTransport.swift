import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The same sealed files in a folder that a server gives over WebDAV: Nextcloud, a NAS, a machine at home. It needs no cloud account and no Apple hardware. The server only ever
/// sees sealed files. An address without https is allowed only on this machine and in a home network, since the password would travel readable.
public struct WebDAVTransport: SyncTransport {
    let folder: URL, login: String, pass: HomePass?
    public let pace: Double
    public init(folder: String, user: String, password: String) throws {
        guard let u = URL(string: folder.hasSuffix("/") ? folder : folder + "/"), let h = u.host?.lowercased(), u.user == nil, u.query == nil else { throw StoreError("That is not the address of a folder.") }
        guard u.scheme == "https" || u.scheme == "http" && Self.isNear(h) else { throw StoreError("This address must begin with https://.") }
        self.folder = u; pass = nil; pace = Self.isNexus(folder, user) ? 60 : 0; login = user.isEmpty ? "" : "Basic " + Data("\(user):\(password)".utf8).base64EncodedString()
    }
    /// The same folder, on a computer at home that runs Nexus: no password is sent, each request is signed instead.
    init(_ t: WebDAVTransport, _ p: HomePass) { folder = t.folder; login = ""; pass = p; pace = 0 }
    /// The student's Nexus account (docs/accounts.md): `…/dav/<place>/`, with the account's number for a name.
    static func isNexus(_ folder: String, _ user: String) -> Bool { user.range(of: "^[a-f0-9]{32}$", options: .regularExpression) != nil && folder.range(of: "/dav/[a-f0-9]{32}/?$", options: .regularExpression) != nil }
    static func isNear(_ h: String) -> Bool {
        let n = h.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        if n.count == 4, !n.contains(nil) { return n[0] == 127 || n[0] == 10 || n[0] == 192 && n[1] == 168 || n[0] == 172 && (16...31).contains(n[1]!) }
        return h == "localhost" || h.hasSuffix(".local")
    }
    private final class Stay: NSObject, URLSessionTaskDelegate, @unchecked Sendable {      // a password is not carried to another place
        func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
    }
    private func ask(_ method: String, _ url: URL, _ headers: [String: String] = [:], _ body: Data? = nil, limit: Int = DeviceExchange.maxBytes) async throws -> (Int, Data) {
        var r = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60); r.httpMethod = method; r.httpBody = body
        if !login.isEmpty { r.setValue(login, forHTTPHeaderField: "Authorization") }; for (k, v) in headers { r.setValue(v, forHTTPHeaderField: k) }
        let signed = pass?.sign(method, Self.path(url), headers["Destination"].flatMap(URL.init(string:)).map(Self.path) ?? "", body ?? Data()); if let signed { r.setValue(signed.header, forHTTPHeaderField: "Authorization") }
        let s = URLSession(configuration: .ephemeral, delegate: Stay(), delegateQueue: nil); defer { s.finishTasksAndInvalidate() }
        let (d, a): (Data, URLResponse) = try await withCheckedThrowingContinuation { done in
            s.dataTask(with: r) { d, a, e in if let d, let a { done.resume(returning: (d, a)) } else { done.resume(throwing: e == nil ? StoreError("The server did not answer.") : StoreError("The server could not be reached. Changes are kept here and sent next time.")) } }.resume()
        }
        let code = (a as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 || code == 403 { throw StoreError("The server did not accept the name or password.") }
        guard d.count <= limit else { throw StoreError("The file is too large.") }
        if let signed, let pass, !pass.isFrom(signed.number, code, d, (a as? HTTPURLResponse)?.value(forHTTPHeaderField: "X-Nexus-Proof")) { throw StoreError("The answer did not come from your computer. Nothing was taken from it.") }
        return (code, d)
    }
    static func path(_ u: URL) -> String { URLComponents(url: u, resolvingAgainstBaseURL: false)?.percentEncodedPath ?? u.path }
    /// Asks for a visit, with a number of our own that only the right computer can answer. Nothing secret is sent.
    func visit(_ key: SymmetricKey) async -> HomePass? {
        let mine = NexusAccount.hex(PairingKey().bytes.prefix(16)); guard let at = URL(string: folder.appendingPathComponent(".nexus-place").absoluteString + "?" + mine) else { return nil }
        var r = URLRequest(url: at, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 4); r.httpMethod = "GET"
        let s = URLSession(configuration: .ephemeral, delegate: Stay(), delegateQueue: nil); defer { s.finishTasksAndInvalidate() }
        let said: String? = await withCheckedContinuation { done in s.dataTask(with: r) { d, a, _ in done.resume(returning: (a as? HTTPURLResponse)?.statusCode == 200 ? d.map { String(decoding: $0, as: UTF8.self) } : nil) }.resume() }
        guard let p = said?.split(separator: " ").map(String.init), p.count == 2, (20...120).contains(p[0].count), HomePass.alike(p[1], HomePass.mac(key, ["place", mine, p[0]])) else { return nil }; return HomePass(key: key, visit: p[0])
    }
    private func file(_ name: String) throws -> URL {
        guard !name.isEmpty, !name.contains("/"), !name.contains("\\"), name != ".." else { throw StoreError("That is not the name of a file.") }
        return folder.appendingPathComponent(name)
    }
    private func fail(_ code: Int) -> StoreError { StoreError(code == 507 ? "The server is full." : "The server refused (\(code)).") }

    private func list() async throws -> String {
        let ask = Data(#"<?xml version="1.0"?><propfind xmlns="DAV:"><prop><getetag/><getcontentlength/><getlastmodified/></prop></propfind>"#.utf8), h = ["Depth": "1", "Content-Type": "application/xml"]
        var (code, d) = try await self.ask("PROPFIND", folder, h, ask, limit: 4_000_000)
        if code == 404 { let (made, _) = try await self.ask("MKCOL", folder); guard made == 201 || made == 405 else { throw StoreError("The folder is not there.") }; (code, d) = try await self.ask("PROPFIND", folder, h, ask, limit: 4_000_000) }
        guard code == 207 else { throw fail(code) }
        return String(decoding: d, as: UTF8.self)
    }
    /// The text of every element of this name, whatever short name the server gave the namespace.
    static func elements(_ name: String, in xml: String) -> [String] {
        guard let r = try? NSRegularExpression(pattern: "<(?:[A-Za-z0-9_-]+:)?\(name)(?:\\s[^>]*)?>([\\s\\S]*?)</(?:[A-Za-z0-9_-]+:)?\(name)>") else { return [] }
        return r.matches(in: xml, range: NSRange(xml.startIndex..., in: xml)).compactMap { Range($0.range(at: 1), in: xml).map { String(xml[$0]) } }
    }
    static func name(_ href: String) -> String? { let t = href.trimmingCharacters(in: .whitespacesAndNewlines); return t.hasSuffix("/") ? nil : t.split(separator: "/").last.flatMap { String($0).removingPercentEncoding } }
    public func names() async throws -> [String] { Self.elements("href", in: try await list()).compactMap(Self.name) }
    public func glance(except mine: String) async -> String? {
        guard let x = try? await list() else { return nil }
        return Self.elements("response", in: x).filter { Self.elements("href", in: $0).first.flatMap(Self.name).map { $0 != mine } ?? false }.map { r in ["href", "getetag", "getcontentlength", "getlastmodified"].flatMap { Self.elements($0, in: r) }.joined(separator: " ") }.sorted().joined(separator: "\n")
    }
    public func read(_ name: String) async throws -> Data { let (c, d) = try await ask("GET", file(name)); guard c == 200 else { throw c == 404 ? StoreError("The file is not there.") : fail(c) }; return d }
    /// Under another name first, then put in place in one step, so nobody reads half a file. A server that cannot move takes it whole.
    public func write(_ name: String, _ data: Data) async throws {
        let to = try file(name), part = try file(".\(name).part"), type = ["Content-Type": "application/octet-stream"]
        let (put, _) = try await ask("PUT", part, type, data)
        if (200..<300).contains(put) {
            let (moved, _) = try await ask("MOVE", part, ["Destination": to.absoluteString, "Overwrite": "T"]); if (200..<300).contains(moved) { return }
            _ = try? await ask("DELETE", part)
        }
        let (c, _) = try await ask("PUT", to, type, data); guard (200..<300).contains(c) else { throw fail(c) }
    }
    public func remove(_ name: String) async throws { let (c, _) = try await ask("DELETE", file(name)); guard (200..<300).contains(c) || c == 404 else { throw fail(c) } }
}

/// One place with several addresses: a computer at home has another number tomorrow, and a name that not every network knows. The first address that proves to be the place is used.
/// Neither side ever sends the password, since this way has no https. The computer proves itself for a number the phone just made up; then every request is signed, with what it asks
/// for and what it carries, and holds once; and every answer is signed too. Somebody in the same network sees sealed files go by and can neither ask, repeat nor change anything.
public struct HomeTransport: SyncTransport {
    let all: [WebDAVTransport], proof: String, key: SymmetricKey
    /// Which address answered last, to be asked first.
    private static let last = NSLock(); nonisolated(unsafe) private static var answered: [String: Int] = [:]
    public static let awayText = "Your computer cannot be reached from here. Changes are kept and sent when it can."
    public init(folders: [String], user: String, password: String) throws {
        guard (1...8).contains(folders.count), password.count >= 20 else { throw StoreError("That is not the address of a folder.") }
        all = try folders.map { try WebDAVTransport(folder: $0, user: user, password: password) }; key = Self.key(user: user, password: password); proof = HomePass.mac(key, ["here"])
    }
    static func key(user: String, password: String) -> SymmetricKey { SymmetricKey(data: SHA256.hash(data: Data("Nexus home 2\n\(user)\n\(password)".utf8))) }
    private func place() async throws -> WebDAVTransport {
        let first = Self.last.withLock { Self.answered[proof] } ?? 0
        for i in all.indices.sorted(by: { ($0 == first ? 0 : 1, $0) < ($1 == first ? 0 : 1, $1) }) { if let v = await all[i].visit(key) { Self.last.withLock { Self.answered[proof] = i }; return WebDAVTransport(all[i], v) } }
        throw StoreError(Self.awayText)
    }
    public func names() async throws -> [String] { try await place().names() }
    public func read(_ name: String) async throws -> Data { try await place().read(name) }
    public func write(_ name: String, _ data: Data) async throws { try await place().write(name, data) }
    public func remove(_ name: String) async throws { try await place().remove(name) }
    public func glance(except mine: String) async -> String? { await (try? await place())?.glance(except: mine) }
}

/// One visit to the computer at home: what signs each request, and tells its answers from anybody else's (the other half is HomeServer.cs).
final class HomePass: @unchecked Sendable {
    private let key: SymmetricKey, visit: String, lock = NSLock(); private var count = 0
    init(key: SymmetricKey, visit: String) { self.key = key; self.visit = visit }
    static func mac(_ key: SymmetricKey, _ parts: [String]) -> String { NexusAccount.hex(HMAC<SHA256>.authenticationCode(for: Data(parts.joined(separator: "\n").utf8), using: key)) }
    static func alike(_ a: String, _ b: String) -> Bool { let x = Array(a.utf8), y = Array(b.utf8); return x.count == y.count && zip(x, y).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0 }
    static func sum(_ d: Data) -> String { NexusAccount.hex(SHA256.hash(data: d)) }
    func sign(_ method: String, _ path: String, _ to: String, _ body: Data) -> (header: String, number: Int) {
        let n = lock.withLock { count += 1; return count }, h = Self.sum(body); return ("Nexus \(visit) \(n) \(h) \(Self.mac(key, ["ask", visit, String(n), method, path, to, h]))", n)
    }
    func isFrom(_ n: Int, _ code: Int, _ body: Data, _ proof: String?) -> Bool { proof.map { Self.alike($0, Self.mac(key, ["answer", visit, String(n), String(code), Self.sum(body)])) } ?? false }
}

/// A server of the student's own in the folder's place, as a device keeps it: in the keychain, whole, because of the password.
public struct SyncServer: Codable, Equatable, Sendable {
    public let address: String, user: String, password: String
    public init(address: String, user: String, password: String) throws {
        self.address = address.trimmingCharacters(in: .whitespacesAndNewlines); self.user = user.trimmingCharacters(in: .whitespaces); self.password = password; _ = try transport()
    }
    public init?(kept: String) { guard let s = try? JSONDecoder().decode(SyncServer.self, from: Data(kept.utf8)) else { return nil }; self = s }
    public var kept: String { (try? JSONEncoder().encode(self)).map { String(decoding: $0, as: UTF8.self) } ?? "" }
    /// A computer at home that keeps the folder itself (Nexus for Windows): its addresses, one after the other.
    public var isNexus: Bool { WebDAVTransport.isNexus(address, user) }
    var addresses: [String] { address.split(separator: " ").map(String.init) }
    /// What it is called on the screen, and in a setup code. Never the name or the password.
    public var name: String { isNexus ? "Nexus account" : URL(string: addresses.first ?? "")?.host ?? address }
    public func transport() throws -> SyncTransport { addresses.count > 1 ? try HomeTransport(folders: addresses, user: user, password: password) : try WebDAVTransport(folder: address, user: user, password: password) }
    /// Asked before it is kept: is the folder there, and may this person write in it?
    public func check() async throws {
        let t = try transport(), n = ".try-\(UUID().uuidString.prefix(8))", d = Data("Nexus".utf8); _ = try await t.names(); try await t.write(n, d)
        let back = try? await t.read(n); try? await t.remove(n); guard back == d else { throw StoreError("The server did not give back what was put there.") }
    }
}
