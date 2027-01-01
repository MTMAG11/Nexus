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
    struct Post: Codable, Hashable, Identifiable { var id: String, who: String, place: String? = nil, text: String, at: Double? = nil, when: String? = nil, files: [MaterialItem.PageFile]? = nil, comments: Int? = nil, url: String? = nil, poll: Bool? = nil, pictures: Int? = nil, whole: String? = nil, talk: [Talk]? = nil }
    var found = false, items: [Post] = [], unread = 0, more: String? = nil
}
struct MemberPage: Codable {
    struct Person: Codable, Hashable, Identifiable { var id: String, name: String, admin: Bool? = nil, url: String? = nil, message: String? = nil }
    var found = false, items: [Person] = [], unread = 0, more: String? = nil, total: Int? = nil
}

struct WorkPage: Codable {
    var found = false, text = "", pictures = 0, submit = "", mine: [MaterialItem.PageFile] = [], comments = 0, rubric = false, links: [MaterialItem.PageFile]? = nil, talk: [Talk]? = nil, criteria: [Criterion]? = nil
    /// What was handed in last.
    var newest: String? { func n(_ u: String) -> Int { URLComponents(string: u)?.queryItems?.first { $0.name == "revision" }?.value.flatMap(Int.init) ?? 0 }; return mine.max { n($0.url) < n($1.url) }?.url }
    struct Level: Codable, Hashable { var title: String, about: String }
    struct Criterion: Codable, Hashable { var title: String, about: String, levels: [Level] }
}
/// Something a person wrote under something.
struct Talk: Codable, Hashable, Identifiable { var id: String, who: String, admin: Bool? = nil, when: String? = nil, text: String, depth: Int? = nil, files: [MaterialItem.PageFile]? = nil, pictures: Int? = nil, isNew: Bool? = nil }
struct DiscussionPage: Codable { var found = false, title = "", text = "", links: [MaterialItem.PageFile] = [], pictures = 0, who = "", posts: [Talk] = [], hidden = false, canPost = false, files: [MaterialItem.PageFile] = [] }
/// What was handed in, with what was said about it.
struct SubmissionPage: Codable { var found = false, when = "", status = "", items: [Talk] = [] }
struct WholePost: Codable { var found = false, text = "", links: [MaterialItem.PageFile] = [] }
struct NotePage: Codable {
    struct Note: Codable, Hashable, Identifiable { var id: String, text: String, when: String, day: String, url: String, kind: String, title: String? = nil, verb: String? = nil, place: String? = nil, course: String? = nil }
    var found = false, items: [Note] = [], unread = 0, more: String? = nil
    var withoutGrades: NotePage { var p = self; p.items.removeAll(where: \.isGrade); return p }
}
extension NotePage.Note { var isGrade: Bool { kind == "grade" } }
struct MessagePage: Codable {
    struct Message: Codable, Hashable, Identifiable { var id: String, title: String, text: String, who: String, when: String, url: String, isNew: Bool? = nil }
    var found = false, items: [Message] = [], unread = 0, more: String? = nil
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
    /// Grades, and what teachers said about handed-in work, which often names one. A line that a grade was posted goes too.
    func forgetGrades() {
        for u in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where ["grades-", "handed-"].contains(where: u.lastPathComponent.hasPrefix) { try? FileManager.default.removeItem(at: u) }
        if let k = read("notifications", NotePage.self), k.page.items.contains(where: \.isGrade) { keep(k.page.withoutGrades, "notifications", at: k.at) }
    }
    static func materials(_ course: String, _ folder: String?) -> String { "materials-\(course)" + (folder.map { "-\($0)" } ?? "") }
    static func grades(_ course: String) -> String { "grades-\(course)" }
}

/// Something in a course's materials, and the folder it lies in.
struct MaterialFound: Identifiable {
    var item: MaterialItem, course: Course, place: FolderPlace
    var id: String { place.school + "/" + (place.folder ?? "") + "/" + item.id }
    /// Every word asked for begins a word of the title.
    func begins(with words: [String]) -> Bool {
        let parts = item.title.split { !$0.isLetter && !$0.isNumber }.map(String.init)
        return words.allSatisfy { w in parts.contains { $0.range(of: w, options: [.anchored, .caseInsensitive, .diacriticInsensitive]) != nil } }
    }
    static func all(_ shelf: PageShelf, _ courses: [Course]) -> [MaterialFound] {
        courses.flatMap { c -> [MaterialFound] in
            guard let school = c.sections.first else { return [] }
            var out: [MaterialFound] = [], seen: Set<String> = [], next = [FolderPlace(course: c.id, school: school, folder: nil, path: [], color: nil)]
            while !next.isEmpty { let p = next.removeFirst()
                guard seen.insert(p.folder ?? "").inserted, let page = shelf.read(PageShelf.materials(school, p.folder), MaterialPage.self)?.page else { continue }
                for i in page.items {
                    out.append(MaterialFound(item: i, course: c, place: p))
                    if i.kind == "folder", let f = i.folder { next.append(FolderPlace(course: c.id, school: school, folder: f, path: p.path + [i.title], color: i.color)) }
                }
            }
            return out
        }
    }
}

/// The signed-in account pages are asked for.
struct PagesReader { var id: UUID, school: SyncAccount?, webSession: UUID?, readsGrades: Bool }
/// Whose pages these are, where they are kept and what may be read: the phone's open account, or the Mac's one.
@MainActor protocol PagesOwner: AnyObject {
    var reader: PagesReader? { get }
    var home: URL? { get }
    var data: AppData { get }
    var courses: [Course] { get }
    /// Counts up when the student takes back "read my grades".
    var gradesTakenBack: Int { get }
}

/// Asks the school for one page at a time, in the student's own session, and keeps the page that asks ready for the next one.
@MainActor @Observable final class CoursePages {
    @ObservationIgnored private weak var model: PagesOwner?
    @ObservationIgnored private var desk: (session: UUID, page: SchoolSession)?
    @ObservationIgnored private var arriving: (session: UUID, task: Task<SchoolSession, Error>)?
    init(_ m: PagesOwner) { model = m }
    /// Signed in on this device, so pages can be asked for.
    var canAsk: Bool { model?.reader?.webSession != nil && model?.reader?.school != nil }
    var shelf: PageShelf? { model?.home.map(PageShelf.init) }
    /// Where a material leads: a link kept in the materials to its place, everything else to its own page.
    func address(of i: MaterialItem) async -> URL? {
        guard let u = URL(string: i.url), i.kind == "link", u.path.contains("/materials/link/view/"), canAsk else { return URL(string: i.url) }
        struct Target: Codable { var url: String }
        guard let t = try? await ask("target", i.url, Target.self), let to = URL(string: t.url), to.scheme == "https" || to.scheme == "http" else { return u }
        return to
    }
    /// Everything the read pages hold, with where it lies, for the search. Read from the shelf once a minute at most, and only this account's.
    @ObservationIgnored private var index: (home: URL, at: Date, all: [MaterialFound])?
    func find(_ query: String) -> [MaterialFound] {
        guard let m = model, let home = m.home else { return [] }
        let words = query.split(separator: " ").map(String.init); guard words.joined().count > 1 else { return [] }
        if index?.home != home || Date().timeIntervalSince(index?.at ?? .distantPast) > 60 { index = (home, Date(), MaterialFound.all(PageShelf(home), m.courses)) }
        let known = Set(m.data.assignments.filter { $0.deletedAt == nil }.compactMap(\.schoologyID))       // work is found as work
        let hits = index!.all.filter { f in f.item.work.map { !known.contains($0) } != false && words.allSatisfy { w in ([f.item.title] + (f.item.files ?? []).map(\.title) + [f.item.about ?? ""]).contains { $0.localizedStandardContains(w) } } }
        // "lab" means the labs before every syllabus.
        let front = Set(hits.filter { $0.begins(with: words) }.map(\.id)); return hits.filter { front.contains($0.id) } + hits.filter { !front.contains($0.id) }
    }
    /// What teachers and classmates wrote in the updates that were read before.
    struct PostFound: Identifiable { var post: FeedPage.Post, course: Course; var id: String { course.id.uuidString + post.id } }
    func findPosts(_ query: String) -> [PostFound] {
        guard let m = model, let shelf else { return [] }
        let words = query.split(separator: " ").map(String.init); guard words.joined().count > 1 else { return [] }
        return m.courses.flatMap { c in
            (c.sections.first.flatMap { shelf.read("updates-\($0)", FeedPage.self)?.page.items } ?? []).filter { p in words.allSatisfy { w in ([p.who, p.text] + (p.files ?? []).map(\.title)).contains { $0.localizedStandardContains(w) } } }.map { PostFound(post: $0, course: c) }
        }
    }
    func close() { arriving?.task.cancel(); arriving = nil; desk?.page.close(); desk = nil }

    /// Whom a page is asked for, and by which permission. An answer that comes when this no longer holds is nobody's: it is neither shown nor kept.
    struct Ticket: Hashable { var account: UUID, session: UUID?, grades: Int? }
    func ticket(_ kind: String) -> Ticket? { model.flatMap { m in m.reader.map { Ticket(account: $0.id, session: $0.webSession, grades: Self.graded.contains(kind) ? m.gradesTakenBack : nil) } } }
    /// Pages that say how the student did: the grade report, and what the teacher wrote on handed-in work.
    private static let graded: Set = ["grades", "submission"]
    var mayReadGrades: Bool { model?.reader?.readsGrades == true }
    /// A page as the student allows it at this moment: without their grades, nothing says that one was posted.
    func allowed<T>(_ p: T) -> T { if !mayReadGrades, let n = p as? NotePage, let out = n.withoutGrades as? T { return out }; return p }
    func holds(_ t: Ticket) -> Bool {
        guard let m = model, let a = m.reader, a.id == t.account, a.webSession == t.session else { return false }
        return t.grades == nil || a.readsGrades && t.grades == m.gradesTakenBack
    }
    /// The page has to say whose it is. One that names nobody is no proof of anything.
    static func check(_ user: Any?, is who: SyncAccount) throws {
        guard let id = user as? String, !id.isEmpty else { throw SchoolProblem.failed("Schoology did not say whose page this is.") }
        guard id == who.userId else { throw SchoolProblem.otherAccount }
    }

    private func ready(_ ticket: Ticket) async throws -> SchoolSession {
        guard holds(ticket) else { throw CancellationError() }
        guard let who = model?.reader?.school, let w = ticket.session else { throw SchoolProblem.signedOut }
        if let desk, desk.session == w { return desk.page }
        if let arriving, arriving.session == w { return try await arriving.task.value }
        close()
        let t = Task { @MainActor in
            let s = SchoolSession(site: SchoolSite(host: who.host), session: w)
            do {
                try await s.arrive("home"); try Self.check(try await s.run("who", wantsGrades: false)["user"], is: who)
                try Task.checkCancellation(); desk = (w, s); return s
            } catch { s.close(); throw error }
        }
        arriving = (w, t); defer { if arriving?.task == t { arriving = nil } }
        return try await t.value
    }
    /// Tests answer in the school's place.
    @ObservationIgnored var testAnswer: (@MainActor (String, String) async throws -> String)?
    func ask<T: Codable>(_ kind: String, _ url: String, _ t: T.Type, preview: String = "", for asked: Ticket? = nil) async throws -> T {
        guard let ticket = asked ?? ticket(kind) else { throw SchoolProblem.signedOut }
        do { let p = try await answer(kind, url, t, preview, ticket); guard holds(ticket) else { throw CancellationError() }; return allowed(p) }
        catch { throw holds(ticket) ? error : CancellationError() }         // why it failed no longer concerns anybody either
    }
    private func answer<T: Codable>(_ kind: String, _ url: String, _ t: T.Type, _ preview: String, _ ticket: Ticket) async throws -> T {
        for again in [false, true] {
            do {
                let text: String
                if let testAnswer { guard holds(ticket) else { throw CancellationError() }; text = try await testAnswer(kind, url) }
                else { text = try await ready(ticket).page(kind, url, preview, user: model?.reader?.school?.userId ?? "") }
                let d = Data(text.utf8)
                if let p = try JSONSerialization.jsonObject(with: d) as? [String: Any], let w = p["problem"] as? String {
                    guard holds(ticket) else { throw CancellationError() }
                    if w == "login", !again { close(); continue }       // the session may only have moved on: ask once more from the start
                    if w == "other" { throw SchoolProblem.otherAccount }; if w == "nobody" { throw SchoolProblem.failed("Schoology did not say whose page this is.") }
                    throw w == "login" ? SchoolProblem.signedOut : SchoolProblem.failed(w == "closed" ? "Your school does not show this." : "Schoology did not answer.")
                }
                return try JSONDecoder().decode(T.self, from: d)
            } catch let e as SchoolProblem { guard holds(ticket) else { throw CancellationError() }; if again || e == .signedOut || e == .otherAccount || e == .offline { close(); throw e }; close(); if case .failed(let why) = e, why.hasPrefix("Your school") { throw e } }
            catch { guard holds(ticket), !Task.isCancelled else { throw CancellationError() }; if again { throw SchoolProblem(error) }; if !(error is CancellationError) { close() } }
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
    private var loading: Asked?
    var isLoading: Bool { loading != nil }
    private struct Asked: Hashable { var name: String, ticket: CoursePages.Ticket? }
    @ObservationIgnored private var asked: Asked?
    /// What is on the screen may not be shown any more.
    func clear() { asked = nil; page = nil; at = nil; problem = nil; loading = nil }
    func show(_ name: String, _ kind: String, _ url: String?, _ pages: CoursePages, now: Date = Date(), force: Bool = false, preview: String = "", isGood: (T) -> Bool) async {
        // Two students of one course ask for a page of the same name: it is another page all the same.
        let ticket = pages.ticket(kind), mine = Asked(name: name, ticket: ticket)
        if asked != mine { clear(); asked = mine }
        if let ticket, !pages.holds(ticket) { clear(); return }      // not even what was kept: the permission is gone
        if page == nil, let k = pages.shelf?.read(name, T.self) { page = pages.allowed(k.page); at = k.at }
        guard let url, let ticket, pages.canAsk, loading != mine, force || at.map({ now.timeIntervalSince($0) > 300 }) ?? true else { return }
        loading = mine; defer { if loading == mine { loading = nil } }
        let shelf = pages.shelf                     // the account may be another one by the time the page is here
        do {
            let p = try await pages.ask(kind, url, T.self, preview: preview, for: ticket); guard asked == mine else { return }
            guard pages.holds(ticket) else { return }                   // asked here once more, at the moment of keeping
            guard isGood(p) else { problem = .failed("This page is not one Nexus can read."); return }
            page = p; at = now; problem = nil; shelf?.keep(p, name, at: now)
        } catch is CancellationError {} catch { if asked == mine, !Task.isCancelled { problem = SchoolProblem(error) } }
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
