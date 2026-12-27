import SwiftUI
import JavaScriptCore
import NexusCore

// What a course holds on Schoology, as course.js reads it. Everything here can be read again, so it is in no backup.

struct MaterialItem: Codable, Identifiable, Hashable {
    var id: String, kind: String, title: String, url: String
    var folder: String? = nil, color: String? = nil, about: String? = nil, note: String? = nil, cut: Bool? = nil, work: String? = nil, locked: Bool? = nil, done: Bool? = nil
    var files: [PageFile]? = nil
    struct PageFile: Codable, Hashable { var title: String, url: String }
}
struct MaterialPage: Codable {
    var found = false, items: [MaterialItem] = []
    /// Rows that were there and not understood. They are said, with the way to the page itself.
    var unread = 0
    var sections: [SchoolSection]? = nil
}
struct SchoolSection: Codable, Hashable, Identifiable { var key: String, title: String, url: String, tool: Bool? = nil, count: Int? = nil; var id: String { key + url } }
struct CourseReport: Codable {
    struct Mark: Codable, Hashable { var percent: Double? = nil, percentShown: String? = nil, letter: String? = nil; var isEmpty: Bool { percent == nil && letter?.isEmpty != false }
        var text: String { let l = letter ?? "", p = percent.map { $0.formatted(.number.precision(.fractionLength(0...2))) + "%" } ?? ""; return l.isEmpty ? p : p.isEmpty ? l : "\(l)  \(p)" } }
    struct Item: Codable, Hashable, Identifiable {
        var id: String, category: String? = nil, title: String, assignmentId: String? = nil, key: String? = nil, score: Double? = nil, max: Double? = nil, percent: Double? = nil, percentShown: String? = nil, letter: String? = nil
        var rubric: Bool? = nil, exception: String? = nil, missing: Bool? = nil, pending: Bool? = nil, exempt: Bool? = nil, graded: Bool? = nil, comment: String? = nil, due: String? = nil, handedIn: Bool? = nil
        /// The number what-if knows it by.
        var entry: String { assignmentId?.isEmpty == false ? assignmentId! : "g" + id }
    }
    struct Category: Codable, Hashable, Identifiable { var id: String, name: String, weight: Double? = nil, grade: Mark, items: [Item] }
    struct Period: Codable, Hashable, Identifiable { var id: String, name: String, weight: Double? = nil, grade: Mark, categories: [Category], items: [Item] }
    var id: String, title: String? = nil, grade: Mark, periods: [Period]
}
struct GradePage: Codable { var found = false, course: CourseReport? = nil, left: Int? = nil }
struct FeedPage: Codable {
    struct Post: Codable, Hashable, Identifiable { var id: String, who: String, place: String? = nil, text: String, at: Double? = nil, when: String? = nil, files: [MaterialItem.PageFile]? = nil, comments: Int? = nil, url: String? = nil, poll: Bool? = nil }
    var found = false, items: [Post] = [], unread = 0, more: String? = nil
}
struct MemberPage: Codable {
    struct Person: Codable, Hashable, Identifiable { var id: String, name: String, admin: Bool? = nil, url: String? = nil, message: String? = nil }
    var found = false, items: [Person] = [], unread = 0, more: String? = nil, total: Int? = nil
}

struct WorkPage: Codable {
    var found = false, text = "", pictures = 0, submit = "", mine: [MaterialItem.PageFile] = [], comments = 0, rubric = false
}

/// Pages kept as they were last read, in the account's own folder. Grades go when the student takes their word back.
struct PageShelf {
    struct Kept<T: Codable>: Codable { var at: Date, page: T }
    let folder: URL
    init(_ home: URL) { folder = home.appendingPathComponent("Pages") }
    private func file(_ name: String) -> URL { folder.appendingPathComponent(name.filter { $0.isLetter || $0.isNumber || $0 == "-" } + ".json") }
    func read<T: Codable>(_ name: String, _ t: T.Type) -> Kept<T>? { (try? Data(contentsOf: file(name))).flatMap { try? JSONDecoder().decode(Kept<T>.self, from: $0) } }
    func keep<T: Codable>(_ page: T, _ name: String, at: Date) {
        let fm = FileManager.default
        if !fm.fileExists(atPath: folder.path) { try? fm.createDirectory(at: folder, withIntermediateDirectories: true); var u = folder, v = URLResourceValues(); v.isExcludedFromBackup = true; try? u.setResourceValues(v) }
        if let d = try? JSONEncoder().encode(Kept(at: at, page: page)) { try? d.write(to: file(name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]); FilePermissions.restrict(file(name)) }
    }
    func forgetGrades() { for u in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where u.lastPathComponent.hasPrefix("grades-") { try? FileManager.default.removeItem(at: u) } }
    static func materials(_ course: String, _ folder: String?) -> String { "materials-\(course)" + (folder.map { "-\($0)" } ?? "") }
    static func grades(_ course: String) -> String { "grades-\(course)" }
}

/// Asks the school for one page at a time, in the student's own session, and keeps the page that asks ready for the next one.
@MainActor @Observable final class CoursePages {
    @ObservationIgnored private weak var model: MobileModel?
    @ObservationIgnored private var desk: (session: UUID, page: SchoolSession)?
    @ObservationIgnored private var arriving: Task<SchoolSession, Error>?
    init(_ m: MobileModel) { model = m }
    /// Signed in on this phone, so pages can be asked for.
    var canAsk: Bool { model?.book.current?.webSession != nil && model?.book.current?.school != nil }
    var shelf: PageShelf? { model?.home.map(PageShelf.init) }
    func close() { arriving?.cancel(); arriving = nil; desk?.page.close(); desk = nil }

    private func ready() async throws -> SchoolSession {
        guard let a = model?.book.current, let w = a.webSession, let who = a.school else { throw SchoolProblem.signedOut }
        if let desk, desk.session == w { return desk.page }
        if let arriving { return try await arriving.value }
        desk?.page.close(); desk = nil
        let t = Task { @MainActor in
            let s = SchoolSession(site: SchoolSite(host: who.host), session: w); try await s.arrive("home")
            // Somebody else signed in here in the meantime: their pages are not this account's.
            guard (try await s.run("who", wantsGrades: false)["user"] as? String).map({ $0.isEmpty || $0 == who.userId }) ?? true else { throw SchoolProblem.otherAccount }
            try Task.checkCancellation(); desk = (w, s); return s
        }
        arriving = t; defer { arriving = nil }
        return try await t.value
    }
    func ask<T: Codable>(_ kind: String, _ url: String, _ t: T.Type, preview: String = "") async throws -> T {
        for again in [false, true] {
            do {
                let s = try await ready(), text = try await s.page(kind, url, preview), d = Data(text.utf8)
                if let p = try JSONSerialization.jsonObject(with: d) as? [String: Any], let w = p["problem"] as? String {
                    if w == "login", !again { close(); continue }       // the session may only have moved on: ask once more from the start
                    throw w == "login" ? SchoolProblem.signedOut : SchoolProblem.failed(w == "closed" ? "Your school does not show this." : "Schoology did not answer.")
                }
                return try JSONDecoder().decode(T.self, from: d)
            } catch let e as SchoolProblem { if again || e == .signedOut || e == .otherAccount || e == .offline { close(); throw e }; close(); if case .failed(let why) = e, why.hasPrefix("Your school") { throw e } }
            catch { if again || error is CancellationError { throw SchoolProblem(error) }; close() }
        }
        throw SchoolProblem.failed("Schoology did not answer.")
    }
    /// What a whole reading saw on its way: every folder and every course's grades, without asking for anything twice.
    static func file(_ o: [String: Any], in home: URL, grades: Bool, at: Date) {
        let shelf = PageShelf(home)
        func each<T: Codable>(_ key: String, _ t: T.Type, _ name: (String) -> String) {
            for (k, v) in o[key] as? [String: Any] ?? [:] { if let d = try? JSONSerialization.data(withJSONObject: v), let p = try? JSONDecoder().decode(T.self, from: d) { shelf.keep(p, name(k), at: at) } }
        }
        each("materials", MaterialPage.self) { "materials-" + $0 }
        if grades { each("reports", GradePage.self, PageShelf.grades) }
    }
}

/// One page on screen: what was kept at once, then what the school says now.
@MainActor @Observable final class PageOnScreen<T: Codable> {
    private(set) var page: T?
    private(set) var at: Date?
    private(set) var problem: SchoolProblem?
    private var loading: String?
    var isLoading: Bool { loading != nil }
    @ObservationIgnored private var asked: String?
    func show(_ name: String, _ kind: String, _ url: String?, _ pages: CoursePages, now: Date = Date(), force: Bool = false, preview: String = "", isGood: (T) -> Bool) async {
        if asked != name { asked = name; page = nil; at = nil; problem = nil }
        if page == nil, let k = pages.shelf?.read(name, T.self) { page = k.page; at = k.at }
        guard let url, pages.canAsk, loading != name, force || at.map({ now.timeIntervalSince($0) > 300 }) ?? true else { return }
        loading = name; defer { if loading == name { loading = nil } }
        let shelf = pages.shelf                     // the account may be another one by the time the page is here
        do {
            let p = try await pages.ask(kind, url, T.self, preview: preview); guard asked == name else { return }
            guard isGood(p) else { problem = .failed("This page is not one Nexus can read."); return }
            page = p; at = now; problem = nil; shelf?.keep(p, name, at: now)
        } catch { if asked == name, !Task.isCancelled { problem = SchoolProblem(error) } }
    }
    func add(_ body: (inout T) -> Void) { if var p = page { body(&p); page = p } }
}

/// What the grade would be: the extension's own arithmetic, so both give the same answer.
@MainActor enum WhatIf {
    struct Entry: Encodable, Equatable { var score: Double, max: Double? }
    struct Outcome: Equatable { var percent: Double?, letter: String?; var before: Double? }
    private static let engine: JSContext? = {
        guard let c = JSContext() else { return nil }
        for f in ["util", "grades", "gpa", "gradebook", "report", "whatif"] { guard let u = Bundle.main.url(forResource: f, withExtension: "js"), let t = try? String(contentsOf: u, encoding: .utf8) else { return nil }; c.evaluateScript(t) }
        c.evaluateScript("""
        function nexusTry(json) { const a = JSON.parse(json), ps = a.course.periods.filter((p) => a.course.periods.length === 1 || NexusReport.NAMED(p) || p.items.length);
          const e = NexusWhatIf.evaluate(ps.map((p) => ({ id: p.id, name: p.name, weight: typeof p.weight === 'number' ? p.weight : null, base: NexusWhatIf.baseOf(fill(p), {}) })), a.entries);
          const out = (r) => r ? { percent: r.percent ?? null, letter: r.letter ?? null } : null;
          return JSON.stringify({ overall: e.overall && { now: out(e.overall.baseline), then: out(e.overall.result) }, periods: e.periods.map((p) => ({ id: p.id, now: out(p.baseline), then: out(p.result) })), needsMax: e.needsMax }); }
        function fill(p) { const i = (x) => ({ ...x, max: x.max ?? null, score: x.score ?? null, letter: x.letter || '', percentShown: x.percentShown || '', exception: x.exception || '' }), g = (x) => ({ percent: x.percent ?? null, letter: x.letter || '' });
          return { ...p, grade: g(p.grade), items: p.items.map(i), categories: p.categories.map((c) => ({ ...c, grade: g(c.grade), items: c.items.map(i) })) }; }
        """)
        return c
    }()
    static func work(_ course: CourseReport, _ entries: [String: Entry]) -> Outcome? {
        struct Ask: Encodable { var course: CourseReport, entries: [String: Entry] }
        guard let engine, let d = try? JSONEncoder().encode(Ask(course: course, entries: entries)), let t = engine.objectForKeyedSubscript("nexusTry")?.call(withArguments: [String(decoding: d, as: UTF8.self)])?.toString(),
              let o = try? JSONSerialization.jsonObject(with: Data(t.utf8)) as? [String: Any] else { return nil }
        // Several periods without weights: how the school makes one grade of them is not known, so the newest with work in it answers.
        let one = o["overall"] as? [String: Any] ?? (o["periods"] as? [[String: Any]])?.last { ($0["now"] as? [String: Any])?["percent"] is Double }
        guard let then = one?["then"] as? [String: Any] else { return nil }
        return Outcome(percent: then["percent"] as? Double, letter: then["letter"] as? String, before: (one?["now"] as? [String: Any])?["percent"] as? Double)
    }
}
