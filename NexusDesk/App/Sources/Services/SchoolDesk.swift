import SwiftUI
import NexusCore

/// One of Schoology's own pages, in a window.
struct SchoolVisit: Codable, Hashable { var url: URL, title: String }

/// Where the shared page reader keeps what it needs on the Mac.
enum SchoolFolders {
    /// Files handed over by the school's pages, until they are saved somewhere. Emptied at every start.
    static var copies: URL { AppPaths.root.appendingPathComponent("Schoology/Copies", isDirectory: true) }
    static var notes: URL { AppPaths.root }
    static var labPort: String { ProcessInfo.processInfo.environment["NEXUSDESK_LABPORT"] ?? "8765" }
}

/// Schoology on this Mac: the student's own sign-in, what it reads and keeps, and where one is in a course. The pages are read with the same files as on
/// the iPhone (Shared/School). The cookies stay in a web store of this Mac's and go nowhere.
@MainActor @Observable final class SchoolDesk: PagesOwner {
    /// A step into a course. Nothing: the course itself.
    enum Step: Hashable { case folder(FolderPlace), work(UUID), talk(DiscussionPlace) }
    private struct Kept: Codable { var id = UUID(), account: SyncAccount, session: UUID?, readsGrades = true, lastRead: Date? = nil, unfinished: Bool? = nil }

    @ObservationIgnored private unowned let model: AppModel
    @ObservationIgnored private(set) lazy var pages = CoursePages(self)
    private var kept: [Kept] = []
    private(set) var gradesTakenBack = 0
    /// Goes up when newer pages were kept.
    private(set) var version = 0
    private(set) var problem: SchoolProblem?
    private var reading: UUID?
    @ObservationIgnored private var tried: Date?
    var isReading: Bool { reading != nil }
    let messages = PageOnScreen<MessagePage>()
    var isSigningIn = false
    private(set) var visit: SchoolVisit?
    private(set) var visits = 0
    var path: [Step] = [] { didSet { pathCourse = model.selectedCourseID } }
    @ObservationIgnored private var pathCourse: UUID?
    var tab = "materials"

    init(_ m: AppModel) {
        model = m
        SchoolProblem.device = "Mac"
        kept = (try? Data(contentsOf: Self.file)).flatMap { try? JSONDecoder().decode([Kept].self, from: $0) } ?? []
    }
    private static var file: URL { AppPaths.root.appendingPathComponent("Schoology/sign-in.json") }
    private func keep() {
        try? FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        do { try JSONEncoder().encode(kept).write(to: Self.file, options: .atomic); FilePermissions.restrict(Self.file) } catch { model.errorMessage = error.localizedDescription }
    }
    private var place: Int? { account.flatMap { a in kept.firstIndex { $0.account == a } } }

    // MARK: What the pages ask
    /// The account this Mac is for, signed in here or not.
    var account: SyncAccount? { model.data.syncLink?.account }
    var host: String { account?.host ?? "" }
    var reader: PagesReader? { place.map { PagesReader(id: kept[$0].id, school: kept[$0].account, webSession: kept[$0].session, readsGrades: kept[$0].readsGrades) } }
    var home: URL? { account.map { DeviceExchange.school(AppPaths.root, $0) } }
    var data: AppData { model.data }
    var courses: [Course] { model.sidebarCourses }
    var isIn: Bool { reader?.webSession != nil }
    var readsGrades: Bool { reader?.readsGrades == true }
    var lastRead: Date? { place.flatMap { kept[$0].lastRead } }
    /// Signed in, or has been: then what was read before is still here to look at.
    var hasPages: Bool { isIn || lastRead != nil }

    // MARK: Going somewhere
    func opensHere(_ u: URL?) -> Bool { isIn && (SchoolSession.isSchool(u) || u?.host != nil && u?.host == host || SchoolSession.isSchoolsGoogle(u)) }
    /// A screen of Nexus's own where there is one, Schoology's page in a window where there is none, and the browser for the rest.
    func open(_ address: String, _ title: String, itself: Bool = false) {
        guard let u = URL(string: address), ["http", "https"].contains(u.scheme) else { return }
        if !itself, let n = SchoolAddress.native(u, title: title, in: model.data) {
            switch n {
            case .work(let id): show(id)
            case .discussion(let d): path.append(.talk(d))
            case .course(let id): go(id, "materials")
            case .grades(let id): go(id, "grades")
            }
            return
        }
        guard opensHere(u) else { BrowserRouter.open(u) { [weak model] in model?.showBrowserSettings() }; return }
        visit = SchoolVisit(url: u, title: title); visits += 1
    }
    func go(_ course: UUID, _ tab: String) { path = []; self.tab = tab; model.selectedCourseID = course; model.section = .school }
    /// An assignment with everything Schoology says of it.
    func show(_ id: UUID) {
        guard let a = model.data.assignments.first(where: { $0.id == id && $0.deletedAt == nil }) else { return }
        guard let c = a.courseID, model.course(c) != nil else { model.editor = .assignment(a, isNew: false); return }
        if model.section != .school || model.selectedCourseID != c { path = [] }
        model.selectedCourseID = c; model.section = .school
        if path.last != .work(id) { path.append(.work(id)) }
    }
    /// Whether the step one is at lies in this course: another one picked in the sidebar begins at its own front page.
    func belongs(_ course: UUID?) -> Bool { pathCourse == course }
    func address(_ course: Course, _ part: String) -> String? { guard !host.isEmpty, let n = course.sections.first, !n.isEmpty else { return nil }; return "https://\(host)/course/\(n)/\(part)" }

    // MARK: Signing in
    func start() async {
        try? FileManager.default.removeItem(at: SchoolFolders.copies)
        await WebStores.finish(keeping: Set(kept.compactMap(\.session)))
        await readIfDue()
    }
    /// After the school's page said who it is.
    func connect(_ who: SyncAccount, session: UUID, grades: Bool) async throws {
        do { try model.linkSchool(who) } catch { await SchoolSession.forget(session); throw error }
        pages.close(); reading = nil
        var old: UUID?
        if let i = place { old = kept[i].session; kept[i].session = session; kept[i].readsGrades = grades } else { kept.append(Kept(account: who, session: session, readsGrades: grades)) }
        keep(); problem = nil
        if !grades { dropGradePages() }
        if let old, old != session { await SchoolSession.forget(old) }
        Task { await read() }
    }
    /// Ends the web session. What was read stays.
    func signOut() async {
        guard let i = place, let w = kept[i].session else { return }
        pages.close(); reading = nil; kept[i].session = nil; keep(); problem = nil
        await SchoolSession.forget(w)
    }
    func setGrades(_ on: Bool) { guard let i = place else { return }; kept[i].readsGrades = on; keep(); if !on { dropGradePages() } else { Task { await read() } } }
    private func dropGradePages() { gradesTakenBack += 1; SchoolSession.refuseGrades(); pages.shelf?.forgetGrades(); version += 1 }
    /// Only when the student asks for their grades to be erased.
    func eraseGrades() {
        dropGradePages(); if let i = place { kept[i].readsGrades = false; keep() }
        guard let home else { return }; let f = home.appendingPathComponent("Grades")
        do { if FileManager.default.fileExists(atPath: f.path) { try FileManager.default.removeItem(at: f) } } catch { model.errorMessage = "Your grades could not be erased. \(error.localizedDescription)" }
    }

    // MARK: Reading
    func readIfDue() async {
        guard let i = place, isIn, !isReading, problem != .signedOut, problem != .otherAccount else { return }
        if let tried, Date().timeIntervalSince(tried) < 300 { return }        // without a connection, not at every turn
        if kept[i].unfinished != true, let last = kept[i].lastRead, Date().timeIntervalSince(last) < 1800 { return }
        await read()
    }
    /// Every course, its folders and its work, as the iPhone reads them. What is here already stays readable whatever happens.
    func read() async {
        guard let account, let i = place, let w = kept[i].session, !isReading else { return }
        let mine = UUID(); reading = mine; tried = Date(); defer { if reading == mine { reading = nil } }
        var full = WebSource(site: SchoolSite(host: account.host), session: w, known: { [weak self] in self.map { SchoolReading.known($0.data) } ?? [:] })
        let first = !data.assignments.contains { $0.sources[SyncSource.browserExtension.rawValue] != nil }, asked = gradesTakenBack
        if first { full.part = { [weak self] r in guard let self, self.reading == mine else { return }; try? self.file(r, isGoingOn: true, asked: asked) } }
        var soon = full; soon.soon = true       // what comes up, before everything else
        var more = false; problem = nil
        for s in first ? [soon, full] : [full] {
            do {
                for round in 1...4 {
                    let asked = gradesTakenBack, r = try await s.read(wantsGrades: readsGrades)
                    guard reading == mine, self.account == account else { return }
                    try file(r, asked: asked); more = r.more
                    if !r.more || r.wait || round == 4 { break }
                }
            } catch is CancellationError { return } catch {
                guard reading == mine, self.account == account else { return }
                problem = SchoolProblem(error); break
            }
        }
        if let i = place, problem == nil { kept[i].lastRead = Date(); kept[i].unfinished = more ? true : nil; keep() }
    }
    private func file(_ r: SchoolReading, isGoingOn: Bool = false, asked: Int) throws {
        guard let who = r.account, who == account, let home else { throw SchoolProblem.otherAccount }
        let grades = readsGrades && asked == gradesTakenBack
        defer { model.schoolNews() }
        try r.file(into: model.store, readsGrades: grades, isGoingOn: isGoingOn, now: Date(), calendar: model.schoolCalendar)
        if grades, !r.grades.isEmpty { try SchoolReading.record(r.grades, account: who, in: home, now: Date()) }
        if let s = r.seen { CoursePages.file(s, in: home, grades: grades, at: Date()); version += 1 }
    }
}
