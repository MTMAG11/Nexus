import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// One school as Schoology's own sign-in page lists it, or as a student typed its address.
public struct School: Codable, Equatable, Hashable, Identifiable, Sendable {
    /// Schoology's number for it, or its address when that is all that is known.
    public var id: String
    public var name: String, place: String
    /// Where its pages are: its own address under schoology.com, or the common one.
    public var host: String
    /// The page signing in begins on.
    public var start: String
    /// It lives at an address outside schoology.com, which Nexus cannot open.
    public var elsewhere: String?
    public static let common = "app.schoology.com"
    /// The apps are told nothing but the school: Schoology's page, where a student picks it there.
    public static let onTheirPage = School(id: "page", name: "Schoology", place: "", host: common, start: "https://app.schoology.com/login/sso")
    /// Schoology's own sign-in with a printed code, for schools that hand them out.
    public static let withCard = School(id: "qr", name: "Schoology", place: "", host: common, start: "https://app.schoology.com/login/qr")

    public init(id: String, name: String, place: String, host: String, start: String, elsewhere: String? = nil) { self.id = id; self.name = name; self.place = place; self.host = host; self.start = start; self.elsewhere = elsewhere }
    /// A school known by its address only.
    public init(host: String) { self.init(id: host, name: host.replacingOccurrences(of: ".schoology.com", with: ""), place: host, host: host, start: "https://\(host)/home") }
    /// The host may be chosen, or found, while signing in: it is whatever the student ends up on.
    public var hostIsOpen: Bool { host == Self.common }

    /// What a student types or pastes: "myschool", "myschool.schoology.com" or a whole address. Only Schoology.
    public static func host(typed: String) -> String? {
        var t = typed.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let r = t.range(of: "://") { guard t[..<r.lowerBound] == "https" || t[..<r.lowerBound] == "http" else { return nil }; t = String(t[r.upperBound...]) }
        t = String(t.prefix { !"/?#".contains($0) }); if !t.contains(".") { t += ".schoology.com" }
        guard isHost(t), t != "www.schoology.com" else { return nil }
        return t
    }
    public static func isKnown(_ s: School) -> Bool { isHost(s.host) && s.elsewhere == nil && s.id != onTheirPage.id && s.id != withCard.id && URL(string: s.start)?.scheme == "https" }
    static func isHost(_ h: String) -> Bool { h.range(of: #"^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+schoology\.com$"#, options: .regularExpression) != nil && h.count <= 200 }
}

/// Schoology's own school search, the one behind "School or Postal Code" on its sign-in page. It needs no account and is asked only for what the
/// student typed; nothing is collected or kept but the schools the student chose. It is not a documented interface, so whatever it
/// answers is checked, and when it does not answer the apps offer Schoology's page and a typed address instead.
public enum SchoolSearch {
    public static let shortest = 3, longest = 30
    public struct Unavailable: Error, Equatable {}
    public static func words(_ typed: String) -> String? {
        let t = typed.split(whereSeparator: \.isWhitespace).joined(separator: " "); return t.count >= shortest ? String(t.prefix(longest)) : nil
    }
    public static func request(_ words: String, at base: URL = URL(string: "https://app.schoology.com")!) -> URLRequest {
        var c = URLComponents(url: base.appendingPathComponent("register/ajax/school"), resolvingAgainstBaseURL: false)!; c.queryItems = [URLQueryItem(name: "jq", value: words), URLQueryItem(name: "limit", value: "40")]
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        var r = URLRequest(url: c.url!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12); r.httpShouldHandleCookies = false; r.setValue("application/json", forHTTPHeaderField: "Accept"); return r
    }
    /// Without cookies and without following it to a sign-in page: a redirect means it no longer answers strangers.
    public static func find(_ words: String, at base: URL = URL(string: "https://app.schoology.com")!) async throws -> [School] {
        let s = URLSession(configuration: .ephemeral, delegate: StayHere(), delegateQueue: nil); defer { s.finishTasksAndInvalidate() }
        let (d, r) = try await s.data(for: request(words, at: base))
        guard (r as? HTTPURLResponse)?.statusCode == 200, d.count < 2_000_000 else { throw Unavailable() }
        return try read(d)
    }
    /// A redirect is the answer, not a place to go on to: what the student typed is sent to Schoology and nowhere else.
    private final class StayHere: NSObject, URLSessionTaskDelegate {
        func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest: URLRequest) async -> URLRequest? { nil }
    }
    public static func read(_ d: Data) throws -> [School] {
        guard let rows = try? JSONSerialization.jsonObject(with: d) as? [[String: Any]] else { throw Unavailable() }
        func text(_ v: Any?, _ n: Int) -> String { let s = v as? String ?? (v as? NSNumber)?.stringValue ?? ""; return String(s.unicodeScalars.filter { $0.value >= 32 && $0.value != 127 }.map(Character.init).prefix(n)).trimmingCharacters(in: .whitespaces) }
        var seen = Set<String>()
        return rows.prefix(100).compactMap { r in
            let id = text(r["id"], 20), name = text(r["title"], 160); guard !id.isEmpty, id.allSatisfy({ $0.isASCII && $0.isNumber }), !name.isEmpty, seen.insert(id).inserted else { return nil }   // "No Schools Found" comes without a number
            let place = text(r["location"], 160).trimmingCharacters(in: CharacterSet(charactersIn: ", ")), domain = text(r["domain"], 200).lowercased(), type = text(r["login_type"], 40)
            if !domain.isEmpty {
                guard School.isHost(domain) else { return School(id: id, name: name, place: place, host: School.common, start: "", elsewhere: domain) }
                return School(id: id, name: name, place: place, host: domain, start: "https://\(domain)/home")
            }
            let plain = "https://\(School.common)/login?&school=\(id)"
            var start = plain
            if type != "schoology", let u = URL(string: text(r["login_url"], 500)), u.scheme == "https", let h = u.host, School.isHost(h), u.user == nil, u.port == nil { start = u.absoluteString }
            return School(id: id, name: name, place: place, host: School.common, start: start)
        }
    }
}

/// The schools used on this phone, newest first, so that nobody looks theirs up twice.
public struct SchoolList {
    public static let key = "schools"; static let most = 6
    public static func read(_ d: UserDefaults) -> [School] { (d.data(forKey: key).flatMap { try? JSONDecoder().decode([School].self, from: $0) } ?? []).filter { School.isHost($0.host) && ($0.start.isEmpty || URL(string: $0.start)?.scheme == "https") } }
    public static func add(_ new: School, _ d: UserDefaults) {
        guard new.id != School.onTheirPage.id, new.id != School.withCard.id, new.elsewhere == nil else { return }
        let all = read(d), same = { (x: School) in x.id == new.id || x.host == new.host && !new.hostIsOpen }
        // Signing in again knows the address only: the name found in the search stays.
        let s = new.id == new.host ? all.first(where: same) ?? new : new
        d.set(try? JSONEncoder().encode(Array(([s] + all.filter { !same($0) && $0.id != s.id }).prefix(most))), forKey: key)
    }
    public static func remove(_ s: School, _ d: UserDefaults) { d.set(try? JSONEncoder().encode(read(d).filter { $0.id != s.id }), forKey: key) }
}
