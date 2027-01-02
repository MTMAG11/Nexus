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

/// What lets a student change or take back what they published: a number and a secret made up on their own device. No account, no address; the service keeps only a
/// mark of the secret. Written as `nxc1.…` it can be taken to another device. The extension has the same in src/cloud.js.
public struct CreatorPass: Equatable, Sendable {
    public let id: String, secret: String
    public init() { id = NexusAccount.hex(PairingKey().bytes.prefix(12)); secret = NexusAccount.b64(PairingKey().bytes) }
    public init?(code: String) {
        let t = code.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ".", omittingEmptySubsequences: false).map(String.init), plain = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")
        guard t.count == 3, t[0] == "nxc1", t[1].count == 24, t[1].allSatisfy({ "0123456789abcdef".contains($0) }), t[2].count == 43, t[2].allSatisfy(plain.contains) else { return nil }; id = t[1]; secret = t[2]
    }
    public var code: String { "nxc1.\(id).\(secret)" }
}
/// Where the app around it keeps the pass: with its other secrets, never in the data.
public struct CreatorKeep {
    public var read: () -> CreatorPass?, write: (CreatorPass?) throws -> Void
    public init(read: @escaping () -> CreatorPass?, write: @escaping (CreatorPass?) throws -> Void) { self.read = read; self.write = write }
    /// The pass, made when there is none. It is kept before the service hears of it: a lost answer then costs nothing.
    public func own() throws -> CreatorPass { if let p = read() { return p }; let p = CreatorPass(); try write(p); return p }
}

/// Themes and school days that others published, and one's own. Looking says nothing about who looks. All of it is data, checked here again.
public enum Community {
    public struct Theme: Identifiable, Sendable { public var id: String, rev: Int, name: String, by: String, license: String, tags: String, value: JSONValue, spec: ThemeSpec, isPicked = false, badges: [String] = [], from = "" }
    /// A row of the gallery's first page, or everything a search found (`title` empty then).
    public struct Shelf: Identifiable, Sendable { public var title: String, items: [Theme]; public var id: String { title }; public init(title: String, items: [Theme]) { self.title = title; self.items = items } }
    /// `updated`: the day it was last changed, as 2026-09-01.
    public struct School: Identifiable, Sendable { public var id: String, rev: Int, plan: SchoolPlan, used: Int, isOver: Bool, updated = "" }
    /// Something of one's own. `state` and `why` are words to show.
    public struct Mine: Identifiable, Sendable, Equatable { public var id: String, isTheme: Bool, title = "", state = "", why = "", isDown = false, asked = false, canChange = false
        public init(id: String, isTheme: Bool) { self.id = id; self.isTheme = isTheme }
    }
    /// One of one's own as it was sent last, so that it can be changed from any device that has the code. `rev`: two devices that change it at once are told.
    public struct Entry: Sendable, Equatable { public var id: String, rev: Int, tags: [String], license: String, school: SchoolPlan.School?, year = "" }
    public struct Me: Sendable, Equatable { public var name: String, waiting: String, isDenied = false, badges: [String], isQuiet: Bool, problem: String?, items: [Mine] }
    public static let tags = ["calm", "cozy", "bright", "minimal", "colorful", "nature", "ocean", "space", "city", "retro", "soft", "seasonal", "focus"]
    public static let orders: [(id: String, text: String)] = [("", "Highlights"), ("new", "Newest"), ("used", "Used most"), ("name", "By name")]
    private static let badgeNames = ["maker": "Theme maker", "helper": "Helped a school", "picked": "Picked by Nexus", "early": "Here from the start", "team": "Nexus"]
    public static let reasons: [(id: String, text: String)] = [("copied", "It uses somebody’s work without permission"), ("offensive", "It is hurtful or not fit for school"), ("personal", "It gives away something private"), ("wrong", "It is wrong or misleading"), ("other", "Something else")]
    public static let licenses: [(id: String, text: String)] = [("CC BY", "Use and change it, naming you (CC BY)"), ("CC0", "Do anything with it (CC0)"), ("CC BY-SA", "Use and change it, naming you, on the same terms (CC BY-SA)"), ("CC BY-NC", "Use and change it, naming you, not for money (CC BY-NC)"), ("All rights reserved", "Only use it in Nexus")]
    private static func path(_ what: String, _ q: [(String, String)]) -> String {
        var c = URLComponents(); c.queryItems = q.filter { !$0.1.isEmpty }.map { URLQueryItem(name: $0.0, value: String($0.1.prefix(200))) }; return "/v1/\(what)?\((c.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B"))"
    }
    private static func badges(_ v: JSONValue?) -> [String] { (v?.list ?? []).prefix(5).compactMap { $0.text.flatMap { badgeNames[$0] } } }
    static func theme(_ x: JSONValue) -> Theme? {
        guard let id = x["id"]?.text, let v = x["theme"], case .object(var o) = v else { return nil }; o["format"] = .string("nexus-theme"); o["version"] = .number(2)
        guard let d = try? JSONEncoder().encode(JSONValue.object(o)), let p = try? PresetTools.parse(d), let made = try? JSONEncoder().encode(p.theme), let spec = try? JSONDecoder().decode(ThemeSpec.self, from: made) else { return nil }
        var t = Theme(id: id, rev: Int(x["rev"]?.amount ?? 1), name: p.name, by: SchoolPlan.words(x["by"], 40), license: licenses.contains { $0.id == x["license"]?.text } ? x["license"]!.text! : "", tags: SchoolPlan.words(x["tags"], 80), value: p.theme, spec: spec)
        if case .bool(true)? = x["picked"] { t.isPicked = true }; t.badges = badges(x["badges"]); let n = SchoolPlan.words(x["from"]?["name"], 60), b = SchoolPlan.words(x["from"]?["by"], 40); if !n.isEmpty { t.from = "Made from “\(n)”" + (b.isEmpty ? "" : " by \(b)") }
        return t
    }
    public static func themes(at s: NexusService, _ query: String = "", dark: Bool? = nil, tag: String = "", order: String = "", after: String = "") async throws -> (items: [Theme], next: String?) {
        let r = try await s.ask("GET", path("themes", [("query", query), ("base", dark.map { $0 ? "dark" : "light" } ?? ""), ("tag", tags.contains(tag) ? tag : ""), ("sort", order), ("cursor", after)])); return ((r["items"]?.list ?? []).compactMap(theme), r["next"]?.text)
    }
    /// What the gallery opens with. Nothing is in it twice.
    public static func shelves(at s: NexusService) async throws -> [Shelf] {
        let r = try await s.ask("GET", "/v1/shelf"); var seen = Set<String>()
        return [("picked", "Picked by Nexus"), ("used", "Used most"), ("new", "New")].map { k, t in Shelf(title: t, items: (r[k]?.list ?? []).prefix(24).compactMap(theme).filter { seen.insert($0.id).inserted }) }.filter { !$0.items.isEmpty }
    }
    public static func schools(at s: NexusService, _ query: String) async throws -> [School] {
        let r = try await s.ask("GET", path("schedules", [("query", query)]))
        return (r["items"]?.list ?? []).compactMap { x in guard let id = x["id"]?.text, let p = try? SchoolPlan.read(x["plan"]) else { return nil }; var over = false; if case .bool(true)? = x["ended"] { over = true }; return School(id: id, rev: Int(x["rev"]?.amount ?? 1), plan: p, used: Int(x["used"]?.amount ?? 0), isOver: over, updated: String((x["updated"]?.text ?? "").prefix(10))) }
    }
    /// Somebody took it: a number for the gallery's order, and nothing about who. It does not matter when it does not arrive.
    public static func used(_ id: String, at s: NexusService) async { _ = try? await s.ask("POST", "/v1/uses", body: .object(["id": .string(id)])) }
    /// `contact` goes along only with the first reason, from somebody whose work it is.
    public static func report(_ id: String, rev: Int, reason: String, text: String = "", contact: String = "", at s: NexusService) async throws {
        _ = try await s.ask("POST", "/v1/reports", body: .object(["id": .string(id), "rev": .number(Double(rev)), "reason": .string(reason), "text": .string(String(text.prefix(500))), "contact": .string(reason == "copied" ? String(contact.prefix(120)) : "")]))
    }

    // MARK: One's own

    private static func own(_ s: NexusService, _ m: String, _ path: String, _ p: CreatorPass, _ body: JSONValue? = nil, sure: Bool = false) async throws -> JSONValue {
        var h = ["Authorization": "Creator \(p.id).\(p.secret)"]; if sure { h["X-Nexus-Confirm"] = "delete" }; return try await s.ask(m, path, headers: h, body: body)
    }
    private static func read(_ r: JSONValue) -> Me {
        func t(_ x: JSONValue, _ k: String) -> String { x[k]?.text ?? "" }; var quiet = false; if case .bool(true)? = r["quiet"] { quiet = true }
        var denied = false; if case .bool(true)? = r["denied"] { denied = true }
        return Me(name: t(r, "name"), waiting: t(r, "waiting"), isDenied: denied, badges: badges(r["badges"]), isQuiet: quiet, problem: ["blocked": "You can’t publish anymore.", "paused": "Publishing is paused for you right now."][t(r, "state")], items: (r["items"]?.list ?? []).compactMap { x in
            guard let id = x["id"]?.text else { return nil }; var m = Mine(id: id, isTheme: t(x, "kind") == "theme"); m.title = t(x, "title"); let st = t(x, "state"), status = t(x, "status"), isOut = x["live"]?.amount != nil
            m.state = st == "removed" ? "Taken down" : st == "held" ? "Hidden for now, I’m checking a report" : isOut && status == "waiting" ? "Out for everyone, and I’m looking at your change" : isOut && status == "refused" ? "Out for everyone, but not your change" : ["waiting": "Waiting for me to look at it", "approved": "Out for everyone", "refused": "Not published"][status] ?? ""
            m.isDown = st == "removed"; m.canChange = st == "open"; m.why = m.isDown ? t(x, "why") : status == "refused" ? t(x, "reason") : ""; m.asked = !t(x, "appeal").isEmpty; return m })
    }
    /// Nil: nothing was published with this pass yet, or it is not known any more.
    public static func me(at s: NexusService, as p: CreatorPass) async throws -> Me? { do { return read(try await own(s, "GET", "/v1/creators/me", p)) } catch let e as NexusService.Refused where e.status == 401 { return nil } }
    public static func entry(_ id: String, at s: NexusService, as p: CreatorPass) async throws -> Entry {
        let r = try await own(s, "GET", "/v1/creators/me/\(id)", p), plan = try? SchoolPlan.read(r["plan"])
        return Entry(id: id, rev: Int(r["rev"]?.amount ?? 1), tags: (r["tags"]?.text ?? "").split(separator: " ").map(String.init).filter(tags.contains), license: r["license"]?.text ?? "", school: plan?.school, year: plan?.year ?? "")
    }
    private static func send(_ what: String, _ o: [String: JSONValue], again: Entry?, name: String?, at s: NexusService, as p: CreatorPass) async throws {
        let n = name.map { String($0.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40)) }, me = read(try await own(s, "POST", "/v1/creators", p, .object(["name": .string(n ?? "")])))
        if let n, n != (me.waiting.isEmpty ? me.name : me.waiting) { _ = try await rename(n, at: s, as: p) }; var o = o; if let a = again { o["rev"] = .number(Double(a.rev)) }
        _ = try await own(s, again == nil ? "POST" : "PUT", "/v1/\(what)" + (again.map { "/" + $0.id } ?? ""), p, .object(o))
    }
    /// `again`: the one of one's own this is a new version of. Until it was looked at, others go on seeing the old one.
    public static func publish(_ t: ThemePreset, name: String, tags: [String], license: String, again: Entry? = nil, at s: NexusService, as p: CreatorPass) async throws {
        guard let d = PresetTools.export(t), let v = try? JSONDecoder().decode(JSONValue.self, from: d) else { throw StoreError("That theme could not be read.") }
        var o: [String: JSONValue] = ["theme": v, "tags": .array(tags.prefix(4).map { .string($0) }), "license": .string(license), "own": .bool(true)]; if let id = origin(t)?.id { o["from"] = .string(id) }; try await send("themes", o, again: again, name: name, at: s, as: p)
    }
    /// The school's page shows no name, so none is asked for.
    public static func publish(_ plan: SchoolPlan, again: Entry? = nil, at s: NexusService, as p: CreatorPass) async throws { try await send("schedules", ["plan": plan.checked().json], again: again, name: nil, at: s, as: p) }
    /// The published theme this one was made from and the revision of it, as `AppData.take` noted it: the terms are those of what was taken, not of what it became since. The number, or the number and the revision.
    public static func origin(_ t: ThemePreset) -> (id: String, words: String, license: String)? {
        guard let a = t.theme["about"], let src = a["source"]?.text, src.hasPrefix("nexus:") else { return nil }; let ref = src.dropFirst(6).split(separator: ".", omittingEmptySubsequences: false); guard let n = ref.first, n.count == 12, n.allSatisfy({ "0123456789abcdef".contains($0) }), ref.count == 1 || ref.count == 2 && Int(ref[1]).map({ $0 > 0 }) == true else { return nil }; let by = a["by"]?.text ?? ""; return (String(src.dropFirst(6)), "It was made from “\(a["from"]?.text ?? "another theme")”" + (by.isEmpty ? "" : " by \(by)") + ", so that will be shown with it.", a["license"]?.text ?? "")
    }
    public static func withdraw(_ m: Mine, at s: NexusService, as p: CreatorPass) async throws { _ = try await own(s, "DELETE", "/v1/\(m.isTheme ? "themes" : "schedules")/\(m.id)", p) }
    public static func rename(_ name: String, at s: NexusService, as p: CreatorPass) async throws -> Me { read(try await own(s, "PATCH", "/v1/creators/me", p, .object(["name": .string(String(name.prefix(40)))]))) }
    public static func quiet(_ on: Bool, at s: NexusService, as p: CreatorPass) async throws -> Me { read(try await own(s, "PATCH", "/v1/creators/me", p, .object(["quiet": .bool(on)]))) }
    /// What was taken down may be answered once.
    public static func askAgain(_ m: Mine, _ text: String, at s: NexusService, as p: CreatorPass) async throws { _ = try await own(s, "POST", "/v1/\(m.isTheme ? "themes" : "schedules")/\(m.id)/appeal", p, .object(["text": .string(String(text.prefix(500)))])) }
    /// Everything published and the name, deleted.
    public static func leave(at s: NexusService, as p: CreatorPass) async throws { do { _ = try await own(s, "DELETE", "/v1/creators/me", p, sure: true) } catch let e as NexusService.Refused where e.status == 401 { } }
}
public extension SchoolPlan {
    /// The days to look at before they are taken, with the times in this person's own way of writing them.
    func lines(_ locale: Locale = .current) -> [(day: String, blocks: [(name: String, time: String)])] {
        var f = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale); f.timeZone = TimeZone(secondsFromGMT: 0)!; func t(_ m: Int) -> String { Date(timeIntervalSince1970: Double(m) * 60).formatted(f) }
        return days.map { ($0.name, $0.blocks.map { ($0.kind == "classPeriod" && $0.label.count <= 2 ? "Period \($0.label)" : $0.label, "\(t($0.start)) – \(t($0.end))") }) }
    }
}
