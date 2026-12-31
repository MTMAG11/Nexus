import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The Nexus service: feedback, what others published, and the optional account. Nothing is asked of it before the student uses one of them.
public struct NexusService: Sendable, Equatable {
    /// Where it is. Empty until it is opened to the public: whatever needs it is then not shown at all. The extension's is in src/core/service.js.
    public static let home = ""
    public let base: String
    /// `given`: a test address, used in place of the built-in one.
    public init?(_ given: String? = nil) {
        guard let b = [given ?? "", Self.home].compactMap(Self.usable).first else { return nil }; base = b
    }
    static func isHere(_ base: String) -> Bool { base.hasPrefix("http://") }
    static func usable(_ t: String) -> String? {
        var t = t.trimmingCharacters(in: .whitespacesAndNewlines); while t.hasSuffix("/") { t.removeLast() }
        guard let u = URL(string: t), let h = u.host?.lowercased(), u.query == nil, u.fragment == nil, u.user == nil, u.scheme == "https" || u.scheme == "http" && (h == "localhost" || h == "127.0.0.1") else { return nil }; return t
    }
    public struct Refused: LocalizedError, Equatable { public var status: Int, code: String, message: String; public var errorDescription: String? { message } }
    private final class Stay: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
    }
    public func ask(_ method: String, _ path: String, token: String? = nil, headers: [String: String] = [:], body: JSONValue? = nil) async throws -> JSONValue {
        guard let u = URL(string: base + path) else { throw StoreError("That is not an address.") }
        var r = URLRequest(url: u, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30); r.httpMethod = method; r.httpShouldHandleCookies = false
        if let token { r.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }; for (k, v) in headers { r.setValue(v, forHTTPHeaderField: k) }
        if let body { r.httpBody = try JSONEncoder().encode(body); r.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        let s = URLSession(configuration: .ephemeral, delegate: Stay(), delegateQueue: nil); defer { s.finishTasksAndInvalidate() }
        let (d, a): (Data, URLResponse) = try await withCheckedThrowingContinuation { done in s.dataTask(with: r) { d, a, _ in if let d, let a { done.resume(returning: (d, a)) } else { done.resume(throwing: Refused(status: 0, code: "offline", message: "The Nexus service could not be reached. Check the connection and try again.")) } }.resume() }
        let code = (a as? HTTPURLResponse)?.statusCode ?? 0, v = d.count <= 8_000_000 ? (try? JSONDecoder().decode(JSONValue.self, from: d)) ?? .null : .null
        if (200..<300).contains(code) { return v }
        let e = v["error"], said = e?["message"]?.text.map { String($0.prefix(300)) }
        throw Refused(status: code, code: e?["code"]?.text ?? "refused", message: said ?? (code == 429 || code >= 500 ? "The Nexus service is busy. Nothing was lost; try again later." : "The Nexus service did not accept this."))
    }
}
extension JSONValue {
    public subscript(_ k: String) -> JSONValue? { if case .object(let o) = self { return o[k] }; return nil }
    public var text: String? { if case .string(let s) = self { return s }; return nil }
    public var amount: Double? { if case .number(let n) = self { return n }; return nil }
    public var list: [JSONValue] { if case .array(let a) = self { return a }; return [] }
}

/// The optional Nexus account, as one device keeps it: whole, with the secrets. It has no name, address or password. One key, the master, opens what the
/// student's devices share, and only they hold it; the recovery code opens a sealed copy of it that the service keeps and cannot open. To the exchange
/// it is a server in the folder's place. The same rules as the extension's src/core/sealed.js; Contracts/account-vectors.json holds both to them.
public struct NexusAccount: Codable, Equatable, Sendable {
    public let base: String, id: String, device: String
    public private(set) var token: String
    private(set) var master: Data
    /// When this device's key was made, and new keys for the account that are on their way: kept before the service knows of them.
    private var turned: Date?, next: Next?
    struct Next: Codable, Equatable, Sendable { var master: Data, epoch: Int }
    public init?(kept: String) { guard let a = try? JSONDecoder().decode(Self.self, from: Data(kept.utf8)) else { return nil }; self = a }
    public var kept: String { (try? JSONEncoder().encode(self)).map { String(decoding: $0, as: UTF8.self) } ?? "" }
    init(base: String, id: String, device: String, token: String, master: Data) { self.base = base; self.id = id; self.device = device; self.token = token; self.master = master; turned = Date() }

    public struct Member: Equatable, Sendable, Identifiable { public var id: String, name: String, kind: String, seen: String, isMe: Bool }

    // MARK: What the keys give

    static func derive(_ key: Data, _ what: String) -> Data { HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: key), salt: Data(count: 32), info: Data("nexus-account|\(what)".utf8), outputByteCount: 32).withUnsafeBytes { Data($0) } }
    static func hex(_ d: some Sequence<UInt8>) -> String { d.map { String(format: "%02x", $0) }.joined() }
    static func b64(_ d: Data) -> String { d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
    static func unb64(_ t: String) -> Data? { var b = t.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/"); while b.count % 4 != 0 { b += "=" }; return Data(base64Encoded: b) }
    static func recovery(_ code: PairingKey) -> (find: String, proof: String, wrap: Data) { (hex(derive(code.bytes, "find").prefix(16)), b64(derive(code.bytes, "proof")), derive(code.bytes, "wrap")) }
    static func space(_ master: Data, _ account: SyncAccount) -> (id: String, key: PairingKey) { (hex(derive(master, "space|" + account.scope).prefix(16)), PairingKey(bytes: derive(master, "sync|" + account.scope))!) }
    private static func mark(_ key: Data, _ what: String) -> Data { Data(SHA256.hash(data: key + Data("|account|\(what)".utf8)).prefix(8)) }
    static func wrap(_ key: Data, _ plain: Data, _ what: String) throws -> String {
        guard let box = try AES.GCM.seal(plain, using: SymmetricKey(data: key), authenticating: Data("account|\(what)".utf8)).combined else { throw StoreError("The key could not be sealed.") }; return b64(DeviceExchange.magic + mark(key, what) + box)
    }
    static func unwrap(_ key: Data, _ text: String?, _ what: String) -> Data? {
        guard let f = text.flatMap(unb64), f.count > 40, f.prefix(4) == DeviceExchange.magic, Data(f.dropFirst(4).prefix(8)) == mark(key, what), let b = try? AES.GCM.SealedBox(combined: Data(f.dropFirst(12))) else { return nil }
        return try? AES.GCM.open(b, using: SymmetricKey(data: key), authenticating: Data("account|\(what)".utf8))
    }

    /// The place and key for one Schoology account. The service sees the place's number and learns no school from it.
    public func place(for account: SyncAccount) throws -> (server: SyncServer, key: PairingKey) {
        let s = Self.space(master, account), t = token.split(separator: ".").map(String.init); guard t.count == 4 else { throw StoreError("The Nexus account on this device is damaged. Leave it, then join again.") }
        return (try SyncServer(address: "\(base)/dav/\(s.id)/", user: t[1], password: "\(t[2]).\(t[3])"), s.key)
    }

    // MARK: Getting in

    private static func kept(_ base: String, _ r: JSONValue, _ master: Data) throws -> NexusAccount {
        guard let id = r["account"]?.text, let d = r["device"]?.text, let t = r["token"]?.text else { throw StoreError("The Nexus service answered something this version does not know.") }; return NexusAccount(base: base, id: id, device: d, token: t, master: master)
    }
    private static func me(_ name: String, _ kind: String) -> JSONValue { .object(["name": .string(String(name.prefix(40))), "kind": .string(kind)]) }
    /// The code is shown to the student and kept nowhere.
    public static func make(at s: NexusService, name: String, kind: String) async throws -> (account: NexusAccount, code: String) {
        let code = PairingKey(), master = PairingKey().bytes, k = recovery(code), r = try await s.ask("POST", "/v1/accounts", body: .object(["find": .string(k.find), "proof": .string(k.proof), "wrap": .string(wrap(k.wrap, master, "wrap")), "device": me(name, kind)])); return (try kept(s.base, r, master), code.text)
    }
    public static func recover(_ text: String, at s: NexusService, name: String, kind: String) async throws -> NexusAccount {
        guard let code = PairingKey(text: text) else { throw StoreError("That code has a mistake in it. Check it letter by letter.") }
        let k = recovery(code), r = try await s.ask("POST", "/v1/recover", body: .object(["find": .string(k.find), "proof": .string(k.proof), "device": me(name, kind)]))
        guard let m = unwrap(k.wrap, r["wrap"]?.text, "wrap"), m.count == 32 else { throw StoreError("The account answered, but its key could not be opened with this code.") }; return try kept(s.base, r, m)
    }

    /// What one device shows to let another in. It works once and for ten minutes; the key in it never reaches the service.
    struct Link: Equatable {
        static let mark = "NEXUS-LINK:"
        var account: String, link: String, secret: String, key: Data, base: String
        var text: String { [Self.mark + "1", account, link, secret, b64(key), b64(Data(base.utf8))].joined(separator: ":") }
        init(account: String, link: String, secret: String, key: Data, base: String) { self.account = account; self.link = link; self.secret = secret; self.key = key; self.base = base }
        init?(_ text: String) {
            let t = text.filter { !$0.isWhitespace }; guard let r = t.range(of: Self.mark), t.utf8.count < 2_000 else { return nil }; let p = t[r.upperBound...].split(separator: ":", omittingEmptySubsequences: false).map(String.init)
            guard p.count == 6, p[0] == "1", p[1].count == 32, p[2].count == 12, p[3].count == 43, let k = unb64(p[4]), k.count == 32, let b = unb64(p[5]), let s = NexusService(String(decoding: b, as: UTF8.self)) else { return nil }
            account = p[1]; link = p[2]; secret = p[3]; key = k; base = s.base
        }
    }
    public static func isLink(_ text: String) -> Bool { text.contains(Link.mark) }
    /// `at`: the address this program uses when it is not the built-in one. A code that names another is refused, whoever shows it.
    public static func join(_ text: String, at allowed: String? = nil, name: String, kind: String) async throws -> NexusAccount {
        guard let l = Link(text), let s = NexusService(l.base) else { throw StoreError("That code is not complete. Copy all of it.") }
        if let ours = NexusService(allowed) { guard ours.base == l.base else { throw StoreError("That code belongs to another service than the one this Nexus uses.") } } else if !NexusService.isHere(l.base) { throw StoreError("There is no Nexus service yet.") }
        let r = try await s.ask("POST", "/v1/links/take", body: .object(["account": .string(l.account), "link": .string(l.link), "secret": .string(l.secret), "device": me(name, kind)]))
        guard let m = unwrap(l.key, r["wrap"]?.text, "link"), m.count == 32 else { throw StoreError("That code is not complete. Copy all of it.") }; return try kept(l.base, r, m)
    }

    // MARK: From a device that is in

    func ask(_ method: String, _ path: String, headers: [String: String] = [:], _ body: JSONValue? = nil) async throws -> JSONValue { guard let s = NexusService(base) else { throw StoreError("The Nexus account on this device is damaged. Leave it, then join again.") }; return try await s.ask(method, path, token: token, headers: headers, body: body) }
    public func linkCode() async throws -> (text: String, until: Date) {
        let key = PairingKey().bytes, r = try await ask("POST", "/v1/account/links", .object(["wrap": .string(Self.wrap(key, master, "link"))])); guard let l = r["link"]?.text, let s = r["secret"]?.text else { throw StoreError("The Nexus service gave no code.") }
        return (Link(account: id, link: l, secret: s, key: key, base: base).text, r["ends"]?.amount.map { Date(timeIntervalSince1970: $0 / 1000) } ?? Date().addingTimeInterval(600))
    }
    /// The one before it opens nothing from then on. An answer that gets lost is asked for once more with the same code.
    public func newRecoveryCode() async throws -> String {
        let code = PairingKey(), k = Self.recovery(code), o = JSONValue.object(["find": .string(k.find), "proof": .string(k.proof), "wrap": .string(try Self.wrap(k.wrap, master, "wrap"))])
        do { _ = try await ask("PUT", "/v1/account/recovery", o) } catch let e as NexusService.Refused where e.status > 0 && e.status < 500 { throw e } catch { do { _ = try await ask("PUT", "/v1/account/recovery", o) } catch let e as NexusService.Refused where e.status > 0 && e.status < 500 { throw e } catch { throw StoreError("The service did not answer, so it is not sure which code counts. Keep the old one, and this one too: \(code.text)") } }
        return code.text
    }
    private static func reads(_ text: String) throws -> (find: String, proof: String, wrap: Data) { guard let c = PairingKey(text: text) else { throw StoreError("That code has a mistake in it. Check it letter by letter.") }; return recovery(c) }
    /// What could shut the student out, or let somebody in for good, is refused with this until the recovery code was entered here. It then holds for ten minutes.
    public static func needsCode(_ e: Error) -> Bool { (e as? NexusService.Refused)?.code == "prove" }
    public func prove(_ text: String) async throws { _ = try await ask("POST", "/v1/account/prove", .object(["proof": .string(Self.reads(text).proof)])) }
    /// A device's key is changed once a week; the service takes none older than thirty days. The one before it holds until the new one was used, so the new one is kept first.
    public func isDue(now: Date = Date()) -> Bool { next != nil || now.timeIntervalSince(turned ?? .distantPast) > 7 * 86400 || (turned ?? now) > now.addingTimeInterval(86400) }
    /// The account as it is to be kept from now on. `keep` it before anything else is asked.
    public func tended() async throws -> NexusAccount {
        var a = self
        if let n = a.next { let e = Int(try await ask("GET", "/v1/account")["epoch"]?.amount ?? 0); if e == n.epoch { a.master = n.master }; a.next = nil }
        if a.isDue(), let t = try? await a.ask("POST", "/v1/account/token")["token"]?.text, t.split(separator: ".").count == 4 { a.token = t; a.turned = Date() }
        return a
    }
    /// Another key for the whole account under the same recovery code, and every other device out: for one that was lost or stolen. What it knows opens nothing new.
    public func newKeys(_ text: String, keep: (NexusAccount) throws -> Void) async throws -> NexusAccount {
        let k = try Self.reads(text), e = Int(try await ask("GET", "/v1/account")["epoch"]?.amount ?? 0) + 1; var a = self; a.next = Next(master: PairingKey().bytes, epoch: e); try keep(a)
        _ = try await ask("POST", "/v1/account/keys", .object(["proof": .string(k.proof), "wrap": .string(Self.wrap(k.wrap, a.next!.master, "wrap"))])); a.master = a.next!.master; a.next = nil; return a
    }
    public func members() async throws -> (devices: [Member], bytes: Int, limit: Int) {
        let r = try await ask("GET", "/v1/account"); return (r["devices"]?.list.compactMap { d in d["id"]?.text.map { Member(id: $0, name: d["name"]?.text ?? "", kind: d["kind"]?.text ?? "", seen: d["seen"]?.text ?? "", isMe: d["me"] == .bool(true)) } } ?? [], Int(r["bytes"]?.amount ?? 0), Int(r["limit"]?.amount ?? 0))
    }
    /// What the others see this device as. The service can read it, so nobody's name is in the one it gets at first.
    public func rename(_ name: String) async throws { _ = try await ask("PATCH", "/v1/account/devices/\(device)", .object(["name": .string(String(name.prefix(40)))])) }
    public func remove(_ member: String) async throws { _ = try await ask("DELETE", "/v1/account/devices/\(member)") }
    public func leave() async throws { do { try await remove(device) } catch let e as NexusService.Refused where ["signed-out", "stale", "not-there"].contains(e.code) { } }
    public func erase() async throws { _ = try await ask("DELETE", "/v1/account", headers: ["x-nexus-confirm": "delete"]) }
    /// Which Schoology accounts are kept here, sealed. With `adding`, that one is written down too.
    @discardableResult public func schools(adding new: SyncAccount? = nil) async throws -> [SyncAccount] {
        struct Vault: Codable { var v = 1; var schools: [SyncAccount] = [] }
        for _ in 0..<4 {
            let r = try await ask("GET", "/v1/account/vault"); var v = Vault()
            if let t = r["vault"]?.text { guard let d = Self.unwrap(master, t, "vault"), let x = try? JSONDecoder().decode(Vault.self, from: d) else { throw StoreError("What this account keeps could not be opened here.") }; v = x }
            guard let new, !v.schools.contains(new) else { return v.schools.filter(\.isValid) }; v.schools.append(new)
            do { _ = try await ask("PUT", "/v1/account/vault", .object(["vault": .string(Self.wrap(master, JSONEncoder().encode(v), "vault")), "version": r["version"] ?? .number(0)])); return v.schools } catch let e as NexusService.Refused where e.code == "changed" { }
        }
        throw StoreError("Another device is changing the account. Try again.")
    }
}
