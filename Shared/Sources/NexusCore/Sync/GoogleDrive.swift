import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The hidden folder that Google Drive gives each app. Nexus asks for that folder and nothing else (`drive.appdata`): it cannot see one file of the student's. Which Google
/// account it is has nothing to do with Schoology, and nobody but this device and Google knows it. Needs the owner's Google Cloud project: without its numbers nothing of
/// this is on any screen (docs/device-ring.md, "Google").
public struct GoogleApp: Codable, Equatable, Sendable {
    public var client: String
    /// Google gives desktop programs one and says that it is no secret. It is put in when a package is built, never kept in the repository.
    public var secret: String?
    /// Where Google and the files are. Another place only in tests, on this computer.
    public var signIn = "https://accounts.google.com/o/oauth2/v2/auth", tokens = "https://oauth2.googleapis.com/token", drive = "https://www.googleapis.com"
    public init(client: String, secret: String? = nil) { self.client = client; self.secret = secret }
    public static let scope = "https://www.googleapis.com/auth/drive.appdata"
    /// Whether the project may ask for calendars too. That is a permission of its own, which the owner has to add at Google (docs/calendar.md).
    public var calendars: Bool?
    /// What a sign-in is for. Each asks for its own permission and nothing else.
    public enum Use: String, Sendable { case drive, calendar, export; var scopes: [String] { switch self { case .drive: [GoogleApp.scope]; case .calendar: GoogleCalendars.scopes; case .export: GoogleShelf.scopes } } }
    /// The number of the owner's project for the Mac and the iPhone, given by whoever builds the app (`NEXUS_GOOGLE_APPLE`, in its Info.plist). Without one Google Drive is on
    /// no screen. Windows and Android bring their own (NexusHost, `drive.offer`).
    static func built(_ t: String?) -> String { t.map { $0.trimmingCharacters(in: .whitespaces) }.flatMap { $0.hasSuffix(".apps.googleusercontent.com") ? $0 : nil } ?? "" }
    /// What this program uses, or nil while Google Drive is not offered. `NEXUS_GOOGLE=http://127.0.0.1:…` is for tests: only an address on this machine is taken.
    public static var here: GoogleApp? {
        if let t = ProcessInfo.processInfo.environment["NEXUS_GOOGLE"], let a = onThisComputer(t) { return a }
        let apple = built(Bundle.main.object(forInfoDictionaryKey: "NexusGoogle") as? String); guard !apple.isEmpty else { return nil }; var a = GoogleApp(client: apple); a.calendars = (Bundle.main.object(forInfoDictionaryKey: "NexusGoogleCalendar") as? String) == "YES"; return a
    }
    /// The same, where Google Calendar may be offered.
    public static var calendar: GoogleApp? { here.flatMap { $0.calendars == true ? $0 : nil } }
    static func onThisComputer(_ t: String) -> GoogleApp? {
        guard let u = URL(string: t), u.scheme == "http", u.host == "127.0.0.1" || u.host == "localhost" else { return nil }
        var a = GoogleApp(client: "test.apps.googleusercontent.com"); a.signIn = t + "/auth"; a.tokens = t + "/token"; a.drive = t; a.calendars = true; return a
    }
    /// The address scheme Google sends an iPhone's or Mac's answer to.
    public var scheme: String { client.split(separator: ".").reversed().joined(separator: ".") }
}

/// One sign-in, from the page that is opened to the answer. PKCE (RFC 7636): what comes back over the address is worth nothing without the number that stays here.
public struct GoogleSignIn: Sendable {
    public let app: GoogleApp, redirect: String, use: GoogleApp.Use
    private let verifier = NexusAccount.b64(PairingKey().bytes + PairingKey().bytes), state = NexusAccount.b64(PairingKey().bytes)
    /// `hint`: the address of the account that was used before, so that Google offers that one.
    private let hint: String?
    public init(_ app: GoogleApp, redirect: String, hint: String? = nil, for use: GoogleApp.Use = .drive) { self.app = app; self.redirect = redirect; self.hint = hint; self.use = use }
    public init(_ app: GoogleApp, hint: String? = nil, for use: GoogleApp.Use = .drive) { self.init(app, redirect: app.scheme + ":/oauth2redirect", hint: hint, for: use) }
    public var page: URL {
        var c = URLComponents(string: app.signIn)!; let proof = NexusAccount.b64(Data(SHA256.hash(data: Data(verifier.utf8))))
        c.queryItems = [("client_id", app.client), ("redirect_uri", redirect), ("response_type", "code"), ("scope", use.scopes.joined(separator: " ")), ("code_challenge", proof), ("code_challenge_method", "S256"), ("state", state), ("access_type", "offline"), ("prompt", hint == nil ? "consent select_account" : "consent")].map { URLQueryItem(name: $0.0, value: $0.1) }
        if let hint { c.queryItems?.append(URLQueryItem(name: "login_hint", value: hint)) }; return c.url!
    }
    public static let schoolText = "Your school doesn’t let you use Nexus with this Google account. You can use a personal Google account, Nexus Cloud, or just this device."
    public static let closedText = "You didn’t finish signing in to Google. If Google said that your school blocks Nexus, use a personal account or another option."
    /// The address Google sent the browser back to.
    public func finish(_ back: URL) async throws -> GoogleLogin {
        let q = Dictionary((URLComponents(url: back, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
        guard q["state"] == state else { throw StoreError("That answer did not belong to this sign-in. Try again.") }
        if let e = q["error"] { throw StoreError(["admin_policy_enforced", "org_internal", "access_not_configured"].contains(e) ? Self.schoolText : Self.closedText) }
        guard let code = q["code"], !code.isEmpty else { throw StoreError(Self.closedText) }
        var f = ["client_id": app.client, "code": code, "code_verifier": verifier, "redirect_uri": redirect, "grant_type": "authorization_code"]; if let s = app.secret { f["client_secret"] = s }
        let (status, o) = try await GoogleLogin.ask(app.tokens, f)
        guard status == 200, let t = o["access_token"]?.text, let r = o["refresh_token"]?.text else { throw StoreError(status == 200 ? "Google did not give lasting access. Try again." : GoogleLogin.why(o)) }
        let given = o["scope"].flatMap(\.text).map { Set($0.split(separator: " ").map(String.init)) }
        guard given.map({ g in use.scopes.allSatisfy(g.contains) }) ?? true else { throw StoreError(use == .export ? "Nexus needs both boxes checked to make its calendar. It can’t see or change your other events. Try again." : use == .calendar ? "Nexus needs both boxes checked to show your calendars. It can’t change anything in them. Try again." : "Nexus needs its own folder in your Google Drive to sync. Leave that box checked, and try again.") }
        return GoogleLogin(app: app, refresh: r, access: t, ends: Date().addingTimeInterval(o["expires_in"]?.amount ?? 3600))
    }
}

/// What lets this device into its folder, as it is kept with the other secrets. It is never sent to another device, and never to Nexus. Leaving only
/// forgets it here: to end Nexus's access at Google is left to the student, because Google deletes the folder with it, for all their devices.
public struct GoogleLogin: Codable, Equatable, Sendable {
    var app: GoogleApp, refresh: String, access: String, ends: Date
    /// The address of the account, to be shown here. It stays on this device.
    public internal(set) var email: String?
    public init?(kept: String) { guard let l = try? JSONDecoder().decode(Self.self, from: Data(kept.utf8)) else { return nil }; self = l }
    public var kept: String { (try? JSONEncoder().encode(self)).map { String(decoding: $0, as: UTF8.self) } ?? "" }
    /// Passes come from the system (Android): nothing lasting is kept.
    public init(app: GoogleApp, pass: String, ends: Date) { self.init(app: app, refresh: "", access: pass, ends: ends) }
    init(app: GoogleApp, refresh: String, access: String, ends: Date) { self.app = app; self.refresh = refresh; self.access = access; self.ends = ends }
    static func why(_ o: JSONValue) -> String { let e = [o["error"]?.text, o["error_description"]?.text, o["error_subtype"]?.text].compactMap { $0 }.joined(separator: " "); return e.contains("admin_policy") ? GoogleSignIn.schoolText : DriveTrouble.signedOut.message }
    static func ask(_ address: String, _ form: [String: String]) async throws -> (Int, JSONValue) {
        var ok = CharacterSet.alphanumerics; ok.insert(charactersIn: "-._~"); let body = form.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: ok) ?? "")" }.joined(separator: "&")
        let (c, d, _) = try await DriveTransport.send("POST", address, ["Content-Type": "application/x-www-form-urlencoded"], Data(body.utf8)); return (c, (try? JSONDecoder().decode(JSONValue.self, from: d)) ?? .null)
    }
}

public enum DriveTrouble: LocalizedError, Equatable {
    /// Google wants the student to sign in again: access was taken back, or ran out.
    case signedOut
    case school, full, busy, away
    public var errorDescription: String? { message }
    public var message: String {
        switch self {
        case .signedOut: "Google wants you to sign in again. Your changes are safe here until then."
        case .school: GoogleSignIn.schoolText
        case .full: "Your Google Drive is full. Nexus keeps your changes here and sends them when there’s room."
        case .busy: "Google Drive is busy right now. Your changes are safe here and it’ll try again."
        case .away: "Google Drive couldn’t be reached. Your changes are safe here and it’ll try again."
        }
    }
}

/// Gives the pass for each visit, and gets a new one when it has run out. One for each device; `changed` is called when there is something new to keep.
public actor GoogleKeeper {
    private var login: GoogleLogin, going: Task<GoogleLogin, Error>?
    private let changed: @Sendable (GoogleLogin) -> Void, other: (@Sendable () async throws -> (pass: String, ends: Date))?
    /// `other`: where the system itself hands out passes (Android), and no lasting key is held here at all.
    public init(_ l: GoogleLogin, other: (@Sendable () async throws -> (pass: String, ends: Date))? = nil, changed: @escaping @Sendable (GoogleLogin) -> Void = { _ in }) { login = l; self.other = other; self.changed = changed }
    public func pass(not old: String? = nil) async throws -> String {
        if login.access != old, login.ends > Date().addingTimeInterval(60) { return login.access }
        if let going { return try await going.value.access }
        let l = login, other = other, t = Task { () throws -> GoogleLogin in
            if let other { let p = try await other(); var n = l; n.access = p.pass; n.ends = p.ends; return n }
            var f = ["client_id": l.app.client, "refresh_token": l.refresh, "grant_type": "refresh_token"]; if let s = l.app.secret { f["client_secret"] = s }
            let (c, o) = try await GoogleLogin.ask(l.app.tokens, f); if c >= 500 || c == 429 { throw DriveTrouble.busy }
            guard c == 200, let a = o["access_token"]?.text else { throw GoogleLogin.why(o) == GoogleSignIn.schoolText ? DriveTrouble.school : DriveTrouble.signedOut }
            var n = l; n.access = a; n.ends = Date().addingTimeInterval(o["expires_in"]?.amount ?? 3600); if let r = o["refresh_token"]?.text { n.refresh = r }; return n
        }
        going = t; defer { going = nil }; let n = try await t.value; login = n; changed(n); return n.access
    }
}

/// The sealed files in that folder. Drive lets two files have the same name; the one that was changed last counts then, and the others go when it is written next.
public final class DriveTransport: SyncTransport, @unchecked Sendable {
    public typealias Pass = @Sendable (_ not: String?) async throws -> String
    struct Entry: Decodable { var id: String, name: String, md5Checksum: String?, size: String?, modifiedTime: String? }
    private let base: String, pass: Pass, lock = NSLock()
    private var known: [String: [Entry]]?
    /// How long a second is while Google asks for patience. Tests make it short.
    nonisolated(unsafe) static var second = 1.0
    public let pace: Double = 20
    /// Sealed bytes that were read before, by what Drive says is in them: a file that has not changed is not carried twice.
    private static let held = NSLock(); nonisolated(unsafe) private static var cache: [String: Data] = [:]; nonisolated(unsafe) private static var order: [String] = []
    private static let mostHeld = 24_000_000
    public init(base: String = "https://www.googleapis.com", pass: @escaping Pass) { self.base = base; self.pass = pass }
    public convenience init(_ app: GoogleApp, _ keeper: GoogleKeeper) { self.init(base: app.drive) { try await keeper.pass(not: $0) } }

    private final class Stay: NSObject, URLSessionTaskDelegate, @unchecked Sendable {      // a pass is not carried to another place
        func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
    }
    private static let session = URLSession(configuration: { let c = URLSessionConfiguration.ephemeral; c.httpCookieStorage = nil; c.urlCache = nil; c.timeoutIntervalForRequest = 60; return c }(), delegate: Stay(), delegateQueue: nil)
    static func send(_ method: String, _ address: String, _ headers: [String: String], _ body: Data?) async throws -> (Int, Data, HTTPURLResponse) {
        guard let u = URL(string: address) else { throw DriveTrouble.away }; var r = URLRequest(url: u, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60); r.httpMethod = method; r.httpBody = body; for (k, v) in headers { r.setValue(v, forHTTPHeaderField: k) }
        let work: (Data, URLResponse)? = await withCheckedContinuation { done in session.dataTask(with: r) { d, a, _ in done.resume(returning: a.map { (d ?? Data(), $0) }) }.resume() }
        try Task.checkCancellation(); guard let (d, a) = work, let h = a as? HTTPURLResponse else { throw DriveTrouble.away }; return (h.statusCode, d, h)
    }
    /// One request, with a new pass when the old one is refused, and patience when Google asks for it.
    private func ask(_ method: String, _ path: String, _ headers: [String: String] = [:], _ body: Data? = nil) async throws -> (Int, Data, HTTPURLResponse) {
        var token = try await pass(nil), renewed = false, tries = 0; let address = path.hasPrefix("http") ? path : base + path
        while true {
            let (c, d, r) = try await Self.send(method, address, headers.merging(["Authorization": "Bearer " + token]) { a, _ in a }, body)
            if c == 401 { if renewed { throw DriveTrouble.signedOut }; renewed = true; token = try await pass(token); continue }
            let e = c == 403 || c == 429 ? (try? JSONDecoder().decode(JSONValue.self, from: d))?["error"] : nil, why = (e?["errors"]?.list.first?["reason"]?.text ?? "") + " " + (e?["status"]?.text ?? "")
            if why.contains("storageQuota") { throw DriveTrouble.full }; if why.contains("domainPolicy") || why.contains("insufficientPermissions") || why.contains("appNotAuthorized") || why.contains("accessNotConfigured") { throw why.contains("insufficient") ? DriveTrouble.signedOut : DriveTrouble.school }
            guard c == 429 || c >= 500 || c == 403 && why.lowercased().contains("limit") else { if c == 403 { throw DriveTrouble.school }; return (c, d, r) }
            tries += 1; guard tries < 4 else { throw DriveTrouble.busy }
            let wait = max(Double(r.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 0, pow(2, Double(tries - 1)) + Double.random(in: 0...1)); guard wait <= 30 else { throw DriveTrouble.busy }; try await Task.sleep(for: .seconds(wait * Self.second))
        }
    }
    /// A plain look at something else of Google's, with the same pass and patience.
    func look(_ path: String, _ q: [String: String]) async throws -> (Int, Data) { let r = try await ask("GET", path + "?" + q.sorted { $0.key < $1.key }.map { "\($0.key)=\(Self.escaped($0.value))" }.joined(separator: "&")); return (r.0, r.1) }
    /// Something else of Google's told or changed, with the same pass and patience.
    func tell(_ method: String, _ path: String, _ body: [String: Any]?) async throws -> (Int, Data) { let r = try await ask(method, path, body == nil ? [:] : ["Content-Type": "application/json; charset=UTF-8"], body.map { try JSONSerialization.data(withJSONObject: $0) }); return (r.0, r.1) }
    static func escaped(_ t: String) -> String { var ok = CharacterSet.alphanumerics; ok.insert(charactersIn: "-._~"); return t.addingPercentEncoding(withAllowedCharacters: ok) ?? "" }
    @discardableResult private func list() async throws -> [String: [Entry]] {
        struct Page: Decodable { var files: [Entry]?, nextPageToken: String? }; var out: [String: [Entry]] = [:], page: String?, count = 0
        repeat {
            let (c, d, _) = try await ask("GET", "/drive/v3/files?spaces=appDataFolder&pageSize=1000&orderBy=" + Self.escaped("modifiedTime desc") + "&fields=" + Self.escaped("nextPageToken,files(id,name,md5Checksum,size,modifiedTime)") + (page.map { "&pageToken=" + Self.escaped($0) } ?? ""))
            guard c == 200, let p = try? JSONDecoder().decode(Page.self, from: d) else { throw DriveTrouble.busy }        // an answer that cannot be read is never an empty folder
            for f in p.files ?? [] { out[f.name, default: []].append(f) }; page = p.nextPageToken; count += 1
        } while page != nil && count < 50
        for k in out.keys { out[k]!.sort { ($0.modifiedTime ?? "", $0.id) > ($1.modifiedTime ?? "", $1.id) } }
        lock.withLock { known = out }; return out
    }
    private func entries(_ name: String) async throws -> [Entry] { if let k = lock.withLock({ known }) { return k[name] ?? [] }; return try await list()[name] ?? [] }
    public func names() async throws -> [String] { Array(try await list().keys) }
    public func read(_ name: String) async throws -> Data {
        var e = try await entries(name).first; if e == nil { e = try await list()[name]?.first }
        guard let e else { throw StoreError("The file is not there.") }; guard (Int(e.size ?? "") ?? 0) <= DeviceExchange.maxBytes else { throw StoreError("The file is too large.") }
        let sum = e.md5Checksum.map { base + $0 }; if let sum, let d = Self.held.withLock({ Self.cache[sum] }) { return d }
        let (c, d, _) = try await ask("GET", "/drive/v3/files/\(Self.escaped(e.id))?alt=media"); guard c == 200 else { if c == 404 { lock.withLock { known = nil } }; throw c == 404 ? StoreError("The file is not there.") : DriveTrouble.busy }
        guard d.count <= DeviceExchange.maxBytes else { throw StoreError("The file is too large.") }
        // Only what really has this sum is kept under it.
        if let sum, let given = e.md5Checksum, Insecure.MD5.hash(data: d).map({ String(format: "%02x", $0) }).joined() == given, d.count <= Self.mostHeld / 4 { Self.held.withLock { if Self.cache.updateValue(d, forKey: sum) == nil { Self.order.append(sum) }; while Self.cache.values.reduce(0, { $0 + $1.count }) > Self.mostHeld, !Self.order.isEmpty { Self.cache[Self.order.removeFirst()] = nil } } }
        return d
    }
    public func write(_ name: String, _ data: Data) async throws {
        guard !name.isEmpty, name.utf8.count <= 200, name.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "-._".contains($0)) }) else { throw StoreError("That is not the name of a file.") }
        let was = try await entries(name), fields = "fields=" + Self.escaped("id,name,md5Checksum,size,modifiedTime"), e: Entry?
        func sent(_ r: (Int, Data, HTTPURLResponse)) throws -> Entry? { if r.0 == 404 { return nil }; guard (200..<300).contains(r.0), let e = try? JSONDecoder().decode(Entry.self, from: r.1) else { throw DriveTrouble.busy }; return e }
        func large(_ method: String, _ path: String, _ about: Data) async throws -> Entry? {
            let r = try await ask(method, path + "?uploadType=resumable&" + fields, ["Content-Type": "application/json; charset=UTF-8", "X-Upload-Content-Length": String(data.count)], about)
            guard r.0 == 200, let to = r.2.value(forHTTPHeaderField: "Location") else { return try sent(r) }
            guard let a = URL(string: to), let b = URL(string: base), a.scheme == b.scheme, a.host == b.host, a.port == b.port else { throw DriveTrouble.busy }; return try sent(await ask("PUT", to, ["Content-Type": "application/octet-stream"], data))
        }
        if let f = was.first, let done = try await data.count > 5_000_000 ? large("PATCH", "/upload/drive/v3/files/\(Self.escaped(f.id))", Data("{}".utf8)) : sent(ask("PATCH", "/upload/drive/v3/files/\(Self.escaped(f.id))?uploadType=media&" + fields, ["Content-Type": "application/octet-stream"], data)) { e = done }
        else {
            let about = Data(#"{"name":"\#(name)","parents":["appDataFolder"]}"#.utf8)
            if data.count > 5_000_000 { e = try await large("POST", "/upload/drive/v3/files", about) }
            else {
                let cut = "nexus-" + RingBox.random(16); var b = Data("--\(cut)\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n".utf8); b.append(about); b.append(Data("\r\n--\(cut)\r\nContent-Type: application/octet-stream\r\n\r\n".utf8)); b.append(data); b.append(Data("\r\n--\(cut)--\r\n".utf8))
                e = try sent(await ask("POST", "/upload/drive/v3/files?uploadType=multipart&" + fields, ["Content-Type": "multipart/related; boundary=\(cut)"], b))
            }
        }
        guard let e else { throw DriveTrouble.busy }; for x in was.dropFirst() where x.id != e.id { _ = try? await ask("DELETE", "/drive/v3/files/\(Self.escaped(x.id))") }
        lock.withLock { known?[name] = [e] }
    }
    public func remove(_ name: String) async throws {
        for e in try await entries(name) { let (c, _, _) = try await ask("DELETE", "/drive/v3/files/\(Self.escaped(e.id))"); guard (200..<300).contains(c) || c == 404 else { throw DriveTrouble.busy } }
        lock.withLock { known?[name] = nil }
    }
    public func glance(except mine: String) async -> String? { (try? await list())?.filter { $0.key != mine }.map { "\($0.key) \($0.value.first?.md5Checksum ?? $0.value.first?.modifiedTime ?? "")" }.sorted().joined(separator: "\n") }
    /// The address of the account that was signed in to, to show it here. Nil when Google does not say.
    public func email() async -> String? { guard let r = try? await ask("GET", "/drive/v3/about?fields=" + Self.escaped("user(emailAddress)")), r.0 == 200 else { return nil }; return (try? JSONDecoder().decode(JSONValue.self, from: r.1))?["user"]?["emailAddress"]?.text }
}
