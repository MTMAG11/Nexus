import Foundation

/// Words to whoever makes Nexus. Sent only by the student's press, with a list they can read and switch off, and never anything from Schoology.
public struct Feedback: Sendable {
    public enum Kind: String, CaseIterable, Sendable, Identifiable { case bug, feature, appearance, other; public var id: String { rawValue }
        public var title: String { switch self { case .bug: "Something is wrong"; case .feature: "An idea"; case .appearance: "How it looks"; case .other: "Something else" } } }
    /// What was sent from here, and what became of it. `receipt` alone opens or deletes it on the service.
    public struct Sent: Codable, Equatable, Identifiable, Sendable { public var id: String, receipt: String, kind: String, text: String, at: Date, status = "new", reply = ""
        public var state: String { ["seen": "Read", "planned": "Planned", "doing": "Being worked on", "done": "Done", "declined": "Not planned", "gone": "No longer kept"][status] ?? "Sent" } }
    public var kind = Kind.bug, text = "", contact = "", product: String, version: String, platform = "", about: [String: String] = [:]
    /// JPEGs, drawn anew, so nothing but what is seen goes along.
    public var pictures: [Data] = []
    private let id = NexusAccount.hex(PairingKey().bytes.prefix(16)), receipt = NexusAccount.b64(PairingKey().bytes)
    public init(product: String, version: String) { self.product = product; self.version = version }
    public static let promise = "No courses, grades, schoolwork, messages or account numbers are sent.", warning = "Look closely: grades, names or messages in a picture go along with it."
    static let names = ["screen": "Window", "page": "Screen", "theme": "Theme", "language": "Language", "motion": "Animation", "zoom": "Scale", "system": "System", "browser": "Browser"]
    /// What goes along, a line each, for the student to see first.
    public var facts: [String] { ([platform.isEmpty ? nil : "System: \(platform)"] + about.sorted { $0.key < $1.key }.map { $0.value.isEmpty ? nil : "\(Self.names[$0.key] ?? $0.key): \($0.value)" }).compactMap { $0 } }
    /// Sent twice, after an answer that got lost, it is still one: the number is made here.
    public func send(to s: NexusService, facts: Bool, home: URL) async throws {
        let t = Scrub.clean(text).trimmingCharacters(in: .whitespacesAndNewlines); guard t.count >= 5 else { throw StoreError("Write a few words first.") }
        var o: [String: JSONValue] = ["id": .string(id), "receipt": .string(receipt), "kind": .string(kind.rawValue), "product": .string(product), "version": .string(version), "text": .string(String(t.prefix(4000))), "contact": .string(String(Scrub.clean(contact).prefix(120))),
            "pictures": .array(pictures.prefix(3).map { .string("data:image/jpeg;base64," + $0.base64EncodedString()) })]
        if facts { o["platform"] = .string(platform); o["about"] = .object(about.mapValues { .string($0) }) }
        _ = try await s.ask("POST", "/v1/feedback", body: .object(o)); var l = Self.sent(home); l.removeAll { $0.id == id }; l.insert(Sent(id: id, receipt: receipt, kind: kind.rawValue, text: String(t.prefix(90)), at: Date()), at: 0); try Self.keep(l, home)
    }
    private static func file(_ h: URL) -> URL { h.appendingPathComponent("feedback.json") }
    public static func sent(_ home: URL) -> [Sent] { (try? Data(contentsOf: file(home))).flatMap { try? JSONDecoder().decode([Sent].self, from: $0) } ?? [] }
    private static func keep(_ l: [Sent], _ home: URL) throws { try JSONEncoder().encode(Array(l.prefix(40))).write(to: file(home), options: .atomic) }
    /// What became of the ones that are still open.
    public static func check(at s: NexusService, home: URL) async throws -> [Sent] {
        var l = sent(home)
        for i in l.indices.prefix(10) where !(["done", "declined", "gone"].contains(l[i].status) && !l[i].reply.isEmpty) {
            do { let r = try await s.ask("GET", "/v1/feedback/\(l[i].id)", headers: ["Authorization": "Receipt " + l[i].receipt]); l[i].status = r["status"]?.text ?? "new"; l[i].reply = String((r["reply"]?.text ?? "").prefix(2000)) } catch let e as NexusService.Refused where e.status == 404 { l[i].status = "gone" }
        }
        try keep(l, home); return l
    }
    /// Deleted there with its pictures, and forgotten here.
    public static func takeBack(_ one: Sent, at s: NexusService, home: URL) async throws {
        do { _ = try await s.ask("DELETE", "/v1/feedback/\(one.id)", headers: ["Authorization": "Receipt " + one.receipt]) } catch let e as NexusService.Refused where e.status == 404 { }
        try keep(sent(home).filter { $0.id != one.id }, home)
    }
}

/// Themes and school days that others published, and one's own. Looking needs no account and says nothing about who looks. All of it is data, checked here again.
public enum Community {
    public struct Theme: Identifiable, Sendable { public var id: String, rev: Int, name: String, by: String, license: String, tags: String, value: JSONValue, spec: ThemeSpec }
    public struct School: Identifiable, Sendable { public var id: String, rev: Int, plan: SchoolPlan }
    public struct Mine: Identifiable, Sendable, Equatable { public var id: String, isTheme: Bool, title: String, state: String, reason: String
        public init(id: String, isTheme: Bool, title: String = "", state: String = "", reason: String = "") { self.id = id; self.isTheme = isTheme; self.title = title; self.state = state; self.reason = reason }
    }
    public static let reasons: [(id: String, text: String)] = [("copied", "It uses somebody’s work without permission"), ("offensive", "It is hurtful or not fit for school"), ("personal", "It gives away something private"), ("wrong", "It is wrong or misleading"), ("other", "Something else")]
    public static let licenses: [(id: String, text: String)] = [("CC0", "Do anything with it (CC0)"), ("CC BY", "Use and change it, naming you (CC BY)"), ("CC BY-SA", "Use and change it, naming you, on the same terms (CC BY-SA)"), ("CC BY-NC", "Use and change it, naming you, not for money (CC BY-NC)"), ("All rights reserved", "Only use it in Nexus")]
    private static func path(_ what: String, _ q: [(String, String)]) -> String {
        var c = URLComponents(); c.queryItems = q.filter { !$0.1.isEmpty }.map { URLQueryItem(name: $0.0, value: String($0.1.prefix(200))) }; return "/v1/\(what)?\((c.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B"))"
    }
    static func theme(_ x: JSONValue) -> Theme? {
        guard let id = x["id"]?.text, let v = x["theme"], case .object(var o) = v else { return nil }; o["format"] = .string("nexus-theme"); o["version"] = .number(2)
        guard let d = try? JSONEncoder().encode(JSONValue.object(o)), let p = try? PresetTools.parse(d), let made = try? JSONEncoder().encode(p.theme), let spec = try? JSONDecoder().decode(ThemeSpec.self, from: made) else { return nil }
        return Theme(id: id, rev: Int(x["rev"]?.amount ?? 1), name: p.name, by: SchoolPlan.words(x["by"], 40), license: licenses.contains { $0.id == x["license"]?.text } ? x["license"]!.text! : "", tags: SchoolPlan.words(x["tags"], 80), value: p.theme, spec: spec)
    }
    public static func themes(at s: NexusService, _ query: String = "", dark: Bool? = nil, after: String = "") async throws -> (items: [Theme], next: String?) {
        let r = try await s.ask("GET", path("themes", [("query", query), ("base", dark.map { $0 ? "dark" : "light" } ?? ""), ("cursor", after)])); return ((r["items"]?.list ?? []).compactMap(theme), r["next"]?.text)
    }
    public static func schools(at s: NexusService, _ query: String) async throws -> [School] {
        let r = try await s.ask("GET", path("schedules", [("query", query)])); return (r["items"]?.list ?? []).compactMap { x in guard let id = x["id"]?.text, let p = try? SchoolPlan.read(x["plan"]) else { return nil }; return School(id: id, rev: Int(x["rev"]?.amount ?? 1), plan: p) }
    }
    public static func report(_ id: String, rev: Int, reason: String, text: String, at s: NexusService) async throws { _ = try await s.ask("POST", "/v1/reports", body: .object(["id": .string(id), "rev": .number(Double(rev)), "reason": .string(reason), "text": .string(String(text.prefix(500)))])) }

    // MARK: One's own. Only with an account, so that they can be changed or withdrawn later

    public static func publish(_ p: ThemePreset, by: String, tags: String, license: String, as a: NexusAccount) async throws {
        guard let d = PresetTools.export(p), let v = try? JSONDecoder().decode(JSONValue.self, from: d) else { throw StoreError("That theme could not be read.") }
        _ = try await a.ask("POST", "/v1/themes", .object(["theme": v, "by": .string(String(by.prefix(40))), "tags": .string(String(tags.prefix(80))), "license": .string(license), "own": .bool(true)]))
    }
    public static func publish(_ p: SchoolPlan, as a: NexusAccount) async throws { _ = try await a.ask("POST", "/v1/schedules", .object(["plan": p.checked().json])) }
    public static func mine(_ a: NexusAccount) async throws -> [Mine] {
        try await (a.ask("GET", "/v1/account/published")["items"]?.list ?? []).compactMap { x in guard let id = x["id"]?.text else { return nil }
            let st = x["state"]?.text == "removed" ? "Taken down" : ["waiting": "Being looked at", "approved": "Published", "refused": "Not published"][x["status"]?.text ?? ""] ?? ""; return Mine(id: id, isTheme: x["kind"]?.text == "theme", title: x["title"]?.text ?? "", state: st, reason: x["reason"]?.text ?? "") }
    }
    public static func withdraw(_ m: Mine, as a: NexusAccount) async throws { _ = try await a.ask("DELETE", "/v1/\(m.isTheme ? "themes" : "schedules")/\(m.id)") }
}
