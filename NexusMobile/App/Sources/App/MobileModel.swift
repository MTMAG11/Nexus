import SwiftUI
import Observation
import NexusCore
import NexusArt

/// The last three stand in the side of an iPad; on an iPhone they are reached from the others.
enum AppTab: String, CaseIterable { case today, tasks, calendar, courses, school, inbox, grades, projects
    /// Where this is found without a side bar.
    var onPhone: AppTab { switch self { case .inbox: .today; case .grades: .courses; case .projects: .tasks; default: self } }
}

/// What the screens show and what they may ask for. Rules live in NexusCore; this only holds the state and passes requests on.
@MainActor @Observable final class MobileModel {
    private(set) var data = AppData()
    /// Open while the student is customizing: the whole app wears the draft, and nothing of it is kept before Done.
    var studio: StudioRun?
    var wornLook: LookState? { studio?.shown.look ?? data.preferences.look }
    var homePreferences: Preferences { studio?.shown.home(data.preferences) ?? data.preferences }
    func dressed(_ c: Course) -> Course { studio?.shown.dressed(c) ?? c }
    func openStudio() { tab = .today; studio = StudioRun(data.preferences) }
    func closeStudio(keep: Bool) {
        guard let s = studio else { return }; studio = nil; guard keep, s.hasChanged else { return }
        change("Your look is saved") { s.draft.keep(since: s.start, in: &$0) }
    }
    /// A part of Today put away, by itself or while customizing.
    func hide(_ part: DashboardSection, _ away: Bool = true) {
        if studio != nil { var p = homePreferences; DashboardLayout.setHidden(&p, part, away); studio?.adjust { $0.setHome(p) } } else { change(away ? "Hidden: \(part.title)" : nil) { DashboardLayout.setHidden(&$0.preferences, part, away) } }
    }
    /// Today arranged, or its progress drawn otherwise.
    func arrange(_ body: @escaping (inout Preferences) -> Void) {
        if studio != nil { var p = homePreferences; body(&p); studio?.adjust { $0.setHome(p) } } else { change(nil) { body(&$0.preferences) } }
    }
    /// Whether the side bar is there, which has the ways to everywhere, and which course is open beside it.
    var hasSide = false
    var openCourse: UUID?
    /// Goes up when Courses is asked for while a course is open: back to all of them.
    var closesCourse = 0
    /// Worked out once per change, not once per row.
    private(set) var work: [WorkEntry] = []
    /// Past work that was put away without a tick: not in the lists, still there to open.
    private(set) var filed: [WorkEntry] = []
    private(set) var day = DaySnapshot.make(AppData(), now: Date(), calendar: .current)
    private(set) var grades: [String: CourseGrade] = [:]
    private(set) var gradesAt: Date?
    /// Covered on this phone's screen only (the eye).
    var gradesHidden = UserDefaults.standard.bool(forKey: "gradesHidden") { didSet { UserDefaults.standard.set(gradesHidden, forKey: "gradesHidden") } }
    let apple = AppleCalendar(), google = GoogleDays()
    /// Schoolwork that goes the other way, into the student's own calendars.
    @ObservationIgnored private(set) lazy var exports = CalendarExports(apple.store)
    /// Every other calendar on this phone, each event once.
    func otherEvents(from: Date, to: Date, zone: TimeZone) -> [ExternalEvent] { ExternalEvent.once(apple.events(from: from, to: to, zone: zone), google.events(from: from.addingTimeInterval(-86_400), to: to.addingTimeInterval(86_400)).map { $0.onClock(zone, device: .current) }) }
    private(set) var now = Launch.now ?? Date()
    private(set) var book = AccountBook()
    /// Set when saved data is there and cannot be opened. Nothing is written over it.
    private(set) var problem: String?
    private(set) var picturesVersion = 0
    @ObservationIgnored private(set) var store: Store?
    @ObservationIgnored private(set) var home: URL?
    @ObservationIgnored let exchange = ExchangeRunner()
    @ObservationIgnored let watch = ExchangeWatch()
    @ObservationIgnored var folderWatch: FolderWatch?
    let introductions = Introductions()
    /// The student's devices through their Google Drive, by the name this phone keeps them under. Accounts of one student share one.
    @ObservationIgnored var drives: [UUID: DriveDevices] = [:]
    @ObservationIgnored private(set) lazy var pages = CoursePages(self)
    /// A reading left newer pages of the courses.
    var pagesVersion = 0
    /// The list of messages, shared: the mark on the bell goes when the list says it has been read.
    let messages = PageOnScreen<MessagePage>()
    /// Counts how often the student took back "read my grades". What was asked for before that is not kept, also not after a new yes.
    var gradesTakenBack = 0
    @ObservationIgnored let reminders = Reminders()
    @ObservationIgnored private var glancing: Task<Void, Never>?
    /// Unit tests put their own school or folder here.
    @ObservationIgnored var testSources: [SchoolSource]?
    @ObservationIgnored var transport: SyncTransport?
    /// Something changed that Safari's copy does not know yet.
    @ObservationIgnored var safariIsBehind = true

    var tab = AppTab.today
    /// A day the calendar is asked to open on, from a search.
    var showDay: LocalDate?
    var courseToOpen: UUID?
    /// The course that is to show its grades, not its materials. Only that course takes it, also when it is open already.
    var gradesToOpen: UUID?
    func openGrades(_ c: UUID) { gradesToOpen = c; courseToOpen = c; tab = .courses }
    /// Scores that came in the last three days, newest first. The first reading of a course finds none: it has nothing to compare with.
    var newGrades: [(course: Course, change: CourseGrade.Change)] {
        guard book.current?.kind != .school || book.current?.readsGrades != false else { return [] }
        let from = now.timeIntervalSince1970 * 1000 - 3 * 86_400_000
        return courses.flatMap { c in (grade(c)?.changes ?? []).filter { $0.at > from && $0.at <= now.timeIntervalSince1970 * 1000 }.map { (c, $0) } }.sorted { $0.1.at > $1.1.at }
    }
    /// Shown above everything: from a link, a widget or a button.
    var visit: Visit?
    var showsSettings = false
    /// Whether they are on the screen, also while they are closing.
    @ObservationIgnored var settingsAreUp = false
    /// iOS drops a sheet asked for while the last one is still closing, and the flag stays on: asked again, nothing changes, and they never open. So wait until it is gone, and ask anew.
    func openSettings() {
        Task { for _ in 0..<30 where settingsAreUp { try? await Task.sleep(for: .milliseconds(50)) }; if showsSettings { showsSettings = false; try? await Task.sleep(for: .milliseconds(50)) }; showsSettings = true }
    }
    var query = ""
    var focus: FocusTimer?
    var focusWish: FocusWish?
    var notice: Notice?
    /// "Set up from your Mac" is asked for. It is shown above everything else, since the account it makes replaces the screens below.
    /// Set while a backup waits for what the extension inside this app keeps.
    @ObservationIgnored var wantsExtensionBackup = false
    /// Has the extension inside this app hand over what it keeps, or take what waits for it. Nothing where there is none.
    @ObservationIgnored var gatherExtension: () async -> Void = {}
    @ObservationIgnored var nudgeExtension: () -> Void = {}
    /// Shows a page in the Schoology tab, where the extension makes it fit a phone. False where there is no such tab or nobody is signed in.
    @ObservationIgnored var visitSchool: (URL) -> Bool = { _ in false }
    /// Nil: it is on screen already. Files stay on top of what was being read, so that closing them leads back to it.
    /// Whether an address opens inside Nexus, where one is signed in, or in the browser.
    func opensHere(_ u: URL?) -> Bool { SchoolSession.isSchool(u) || u?.host != nil && u?.host == data.syncLink?.account.host || pages.canAsk && SchoolSession.isSchoolsGoogle(u) }
    func schoolLink(_ u: URL, title: String) -> SchoolLink? {
        if SchoolSession.isSchoolsGoogle(u) { return SchoolLink(url: u, title: title) }
        let isFile = u.path.contains("/attachment") || !u.pathExtension.isEmpty
        if !isFile, visitSchool(u) { return nil }
        return SchoolLink(url: u, title: title)
    }
    var wantsSetup = false
    /// Somebody who uses Nexus already gets it from their Google Drive.
    var wantsDrive = false
    /// Another clock than the school's, while travelling.
    var showsLocalTime = false
    var school = SchoolState()
    var sync = SyncState()

    struct Notice: Identifiable { let id = UUID(); var text: String; var undo: UndoChange? }

    init() {
        if let z = Launch.value("zone").flatMap(TimeZone.init(identifier:)) { setenv("TZ", z.identifier, 1); tzset(); NSTimeZone.resetSystemTimeZone(); NSTimeZone.default = z }
        AppPaths.productName = "Nexus"; AppPaths.replicaPrefix = "phone"
        reminders.start(self); AccountBook.clearCopies()
        if Launch.has("still") { UIView.setAnimationsEnabled(false) }      // for tests of other things: XCTest sometimes misses that a keyboard's animation ended, and then waits a minute at every touch
        if Launch.has("reset"), Launch.mayErase { eraseEverythingForATest() }
        do { book = try AccountBook.load(); if let a = book.current { try open(a); agree() } } catch { problem = "\(error.localizedDescription)" }
        if book.current == nil, problem == nil, let s = Launch.value("sample").flatMap(SampleData.Scene.init) { startSample(s); if let t = Launch.value("theme") { change { var l = $0.preferences.look ?? LookState(); l.theme = t; $0.preferences.look = l } } }
    }

    // MARK: Clocks

    var schoolZone: TimeZone { EventClock.zone(data) }
    var travelling: Bool { schoolZone.secondsFromGMT(for: now) != TimeZone.current.secondsFromGMT(for: now) }
    /// The school's zone is only this phone's guess, and something here depends on it.
    var asksForZone: Bool { data.preferences.schoolTimeZoneGuessed == true && (book.current?.webSession != nil || book.current?.usesFeed == true) && data.assignments.contains { $0.hasTime } }
    var clock: CalendarClock { CalendarClock(zone: showsLocalTime && travelling ? .current : schoolZone, now: now) }
    /// Days and deadlines are always the school's.
    var calendar: Calendar { var c = Calendar.current; c.timeZone = schoolZone; return c }
    var today: LocalDate { LocalDate(now, zone: schoolZone) }

    func tick() {
        watchJoining(); meetSafari(); lookForNews()
        guard Launch.now == nil else { return }
        let d = Date(); guard Int(d.timeIntervalSince1970 / 60) != Int(now.timeIntervalSince1970 / 60) else { return }
        now = d; settleFocus(); Task { await showClasses() }
        if store?.readClock() == true { data = store!.data }
        derive()
    }
    private func derive() {
        work = WorkList.items(data, now: now, calendar: calendar); filed = WorkList.filed(data, now: now, calendar: calendar)
        day = DaySnapshot.make(data, now: now, calendar: calendar)
    }
    func reload() {
        guard let store, let home else { return }
        data = store.data
        let g = DeviceExchange.grades(home: home, account: data.syncLink?.account)
        grades = g?.courses ?? [:]; gradesAt = g.map { Date(timeIntervalSince1970: $0.at / 1000) }
        picturesVersion += 1; safariIsBehind = true
        derive(); reminders.plan(self); leaveGlance(); exports.touch()
    }

    // MARK: Changes

    /// Makes a change and, when it has a name, offers to take it back.
    @discardableResult func change(_ name: String? = nil, _ body: (inout AppData) -> Void) -> Bool {
        guard let store else { return false }
        let before = store.data
        do { try store.mutate { body(&$0) } } catch { notice = Notice(text: "That could not be saved. \(error.localizedDescription)"); return false }
        data = store.data; derive(); safariIsBehind = true
        if let name { let u = UndoChange(before: before, after: store.data); if !u.isEmpty { notice = Notice(text: name, undo: u) } }
        syncSoon(); reminders.plan(self); glanceSoon(); exports.touch()
        return true
    }
    /// A row of ticks leaves widgets one new picture, not ten.
    private func glanceSoon() { glancing?.cancel(); glancing = Task { try? await Task.sleep(for: .milliseconds(600)); if !Task.isCancelled { leaveGlance(); await showClasses() } } }
    func undo() {
        guard let u = notice?.undo else { return }
        notice = nil
        change { u.revert(&$0) }
    }

    func entry(_ ref: WorkEntry.Ref) -> WorkEntry? { work.first { $0.id == ref } ?? filed.first { $0.id == ref } }
    func setDone(_ ref: WorkEntry.Ref, _ done: Bool) {
        guard let e = entry(ref), e.isDone != done else { return }
        change(done ? "Done: \(e.title)" : "Not done: \(e.title)") { d in
            switch ref {
            case .task(let id): TaskActions.setCompleted(done, task: id, in: &d, now: self.now, calendar: self.calendar)
            case .assignment(let id): AssignmentActions.apply(done ? .complete : .reopen, to: [id], in: &d, now: self.now)
            }
        }
    }
    func setStar(_ ref: WorkEntry.Ref, _ on: Bool) {
        let day = on ? today.instant(minute: 720, in: schoolZone) : nil
        change { d in
            switch ref {
            case .task(let id): if let i = d.tasks.firstIndex(where: { $0.id == id }) { d.tasks[i].priorityDay = day }
            case .assignment(let id): if let i = d.assignments.firstIndex(where: { $0.id == id }) { d.assignments[i].priorityDay = day }
            }
        }
    }
    func deleteTask(_ id: UUID) { change("Deleted") { d in if let i = d.tasks.firstIndex(where: { $0.id == id }) { d.tasks[i].deletedAt = self.now } } }
    /// A task is moved to a day, keeping its time when it has one.
    func move(_ id: UUID, to day: LocalDate) { move([.task(id)], to: day) }

    // MARK: Several at once, taken back at once

    private func several(_ n: Int, _ word: String) -> String { n == 1 ? word : "\(word) \(n)" }
    /// Only tasks move: a teacher's date is the teacher's.
    func move(_ refs: Set<WorkEntry.Ref>, to day: LocalDate) {
        let ids = refs.compactMap { if case .task(let id) = $0 { return id }; return nil }; guard !ids.isEmpty else { return }
        change(several(ids.count, "Moved")) { d in
            for id in ids {
                guard let i = d.tasks.firstIndex(where: { $0.id == id }) else { continue }; let t = d.tasks[i]
                if let due = t.dueDate { let from = DueDate.day(due, hasTime: t.hasTime, calendar: self.calendar); TaskActions.move(id, days: from.days(until: day), minutes: 0, in: &d, now: self.now) }
                else { d.tasks[i].dueDate = DueDate.dateOnly(day); d.tasks[i].hasTime = false }
            }
        }
    }
    func setDone(_ refs: Set<WorkEntry.Ref>, _ done: Bool) {
        let all = refs.compactMap(entry).filter { $0.isDone != done }; guard !all.isEmpty else { return }
        change(several(all.count, done ? "Done:" : "Not done:")) { d in
            for e in all { switch e.id {
            case .task(let id): TaskActions.setCompleted(done, task: id, in: &d, now: self.now, calendar: self.calendar)
            case .assignment(let id): AssignmentActions.apply(done ? .complete : .reopen, to: [id], in: &d, now: self.now)
            } }
        }
    }
    func setStar(_ refs: Set<WorkEntry.Ref>, _ on: Bool) {
        let day = on ? today.instant(minute: 720, in: schoolZone) : nil
        change(on ? several(refs.count, "Prioritized") : "Star removed") { d in
            for r in refs { switch r {
            case .task(let id): if let i = d.tasks.firstIndex(where: { $0.id == id }) { d.tasks[i].priorityDay = day }
            case .assignment(let id): if let i = d.assignments.firstIndex(where: { $0.id == id }) { d.assignments[i].priorityDay = day }
            } }
        }
    }
    func delete(_ refs: Set<WorkEntry.Ref>) {
        let ids = Set(refs.compactMap { if case .task(let id) = $0 { return id }; return nil }); guard !ids.isEmpty else { return }
        change(several(ids.count, "Deleted")) { d in for i in d.tasks.indices where ids.contains(d.tasks[i].id) { d.tasks[i].deletedAt = self.now } }
    }

    func course(_ id: UUID?) -> Course? { id.flatMap { i in data.courses.first { $0.id == i } } }
    var courses: [Course] {
        data.courses.filter { !$0.archived && $0.hidden != true }.sorted { a, b in
            if (a.pinned == true) != (b.pinned == true) { return a.pinned == true }
            if a.order != b.order { return (a.order ?? .max) < (b.order ?? .max) }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }
    func grade(_ c: Course) -> CourseGrade? { c.sections.lazy.compactMap { self.grades[$0] }.first }

    // MARK: Accounts

    private func open(_ a: PhoneAccount) throws {
        let home = try AccountBook.openHome(a.id)
        AppPaths.home = home
        let s = try Store(url: home.appendingPathComponent("nexus.sqlite"))
        try FullRestore.recover(s, home: home)                      // a restore that was broken off is finished or undone before anything is shown
        // Not merely because the app was started: what was asked for again in an hour, and a running timer's end, were set by the last one.
        let another = a.id != book.currentID; if another { pages.close(); messages.clear(); reminders.clear(); showsSettings = false }
        try? DeviceExchange.settle(s, home: home)                   // if it cannot now, the exchange refuses to send until it can
        // The first alpha took the place where the phone was for the school's and did not say so. A zone that was chosen says when.
        if a.kind != .sample, s.data.preferences.schoolTimeZone != nil, s.data.preferences.schoolTimeZoneGuessed == nil, s.data.preferences.schoolTimeZoneAt == nil { try? s.mutate(stamping: false) { $0.preferences.schoolTimeZoneGuessed = true } }
        if !a.readsGrades { PageShelf(home).forgetGrades() }        // feedback was kept without permission until 0.8.1
        apple.use(a.id.uuidString); let id = a.id; google.use(Secrets.read(.days, id), file: home.appendingPathComponent("google-calendar.json")) { try Secrets.write($0, .days, id) }
        exports.use(folder: a.kind == .sample ? nil : home, google: a.kind == .sample ? nil : Secrets.read(.export, id), here: { [weak self] in (self?.store?.data ?? AppData(), self?.now ?? Date(), self?.calendar ?? .current) }) { try Secrets.write($0, .export, id) }
        store = s; self.home = home; let timer = focus; focus = FocusTimer.load(home); if another, timer != nil || focus != nil { FocusAlert.set(focus); let t = focus; Task { await Live.show(t) } }; showsLocalTime = false; notice = nil
        school = SchoolState(); school.lastRead = s.data.syncRuns.filter { $0.status != .failed }.map(\.date).max(); school.isUnfinished = SchoolState.wasBrokenOff(home); sync = SyncState(); sync.load(a); resumeJoining(a.id)
        reload(); if another { Task { await showClasses() } }         // the other one's day does not stay on the lock screen
    }
    /// An exchange belongs to the account it began with, so that account stays open until it has really ended. Switching ends it first.
    func use(_ id: UUID) {
        if exchange.isBusy { Task { await exchange.stop(); use(id) }; return }
        guard let a = book.accounts.first(where: { $0.id == id }), id != book.currentID else { return }
        let old = book.current
        do { try open(a); book.currentID = id; try book.save(); agree(); tab = .today; Task { await syncDevices() } } catch { goBack(to: old); notice = Notice(text: "That account could not be opened. \(error.localizedDescription)") }
    }
    @discardableResult func add(_ a: PhoneAccount) -> Bool {
        guard !exchange.isBusy else { notice = Notice(text: "Still exchanging with your devices. Try again in a moment."); return false }
        let old = book.current
        do { try open(a); book.accounts.append(a); book.currentID = a.id; try book.save(); return true } catch {
            // Nothing was in it yet. What was open before is as good as it was, so a full phone is no reason to lock everything away.
            book.accounts.removeAll { $0.id == a.id }; goBack(to: old); try? FileManager.default.removeItem(at: AccountBook.home(a.id))
            if old == nil { problem = error.localizedDescription } else { notice = Notice(text: "The account could not be added. \(error.localizedDescription)") }
            return false
        }
    }
    /// The account that was open stays the one that is, on the screen and in the book.
    private func goBack(to old: PhoneAccount?) {
        store = nil; home = nil; AppPaths.home = nil
        if let old { do { try open(old) } catch { problem = error.localizedDescription } }
        book.currentID = old?.id
    }
    /// Which Schoology account this is, taken from its data when a restore or a sign-in was broken off between the two.
    private func agree() {
        guard let i = book.accounts.firstIndex(where: { $0.id == book.currentID }), book.accounts[i].kind != .sample, let link = data.syncLink?.account, book.accounts[i].school == nil, !book.accounts.contains(where: { $0.school == link }) else { return }
        update { $0.school = link; $0.kind = .school }
    }
    func letGo(of session: UUID) { book.letGo(of: session, except: book.currentID) }
    func update(_ body: (inout PhoneAccount) -> Void) {
        guard let i = book.accounts.firstIndex(where: { $0.id == book.currentID }) else { return }
        body(&book.accounts[i]); do { try book.save() } catch { notice = Notice(text: "That could not be saved.") }
    }
    func startLocal() { if add(PhoneAccount(kind: .local, name: "My school")) { change { SchoolTime.guess(TimeZone.current.identifier, in: &$0) } } }
    func startSample(_ scene: SampleData.Scene = .busy) {
        var a = PhoneAccount(kind: .sample, name: "Sample student"); a.school = SampleData.account; a.readsGrades = true
        guard add(a), let store, let home else { return }
        do {
            try SampleData.fill(store, scene: scene, now: now)
            if scene != .empty { SampleData.pages(in: home, now: now) }
            if scene != .empty, let bytes = try? JSONEncoder().encode(SampleData.grades(now: now)) { GradeShare.stage(bytes, account: SampleData.account, inbox: home.appendingPathComponent("Inbox")); GradeShare.drain(inbox: home.appendingPathComponent("Inbox"), linked: SampleData.account, into: home.appendingPathComponent("Grades")) }
            school.lastRead = now; reload()
        } catch { problem = error.localizedDescription }
    }
    /// Removes an account's data from this phone: its folder, its secrets and its web session.
    func remove(_ id: UUID) async {
        if book.currentID == id { pages.close(); school.reading = nil; await exchange.stop() }      // a page that is still open holds the web session
        guard let a = book.accounts.first(where: { $0.id == id }) else { return }
        if book.currentID == id { store = nil; home = nil; AppPaths.home = nil; data = AppData(); grades = [:]; focus = nil; FocusAlert.set(nil); derive(); reminders.clear(); leaveGlance(); await Live.show(nil as FocusTimer?); await showClasses() }
        await leaveDrive(id); let shared = book.accounts.contains { $0.id != id && SyncState.driveID($0.id) == id }      // another account here still shares with those devices
        for n in Secrets.Name.allCases where n != .ring || !shared { try? Secrets.write(nil, n, id) }
        SyncState.forget(id); AppleCalendar.forget(id.uuidString); leaveSafari(a.school)
        // Said before it is done, so nothing opens it again meanwhile.
        if let w = a.webSession { if let i = book.accounts.firstIndex(where: { $0.id == id }) { book.accounts[i].webSession = nil; try? book.save() }; await SchoolSession.forget(w) }
        AccountBook.clearCopies()
        do { if FileManager.default.fileExists(atPath: AccountBook.home(id).path) { try FileManager.default.removeItem(at: AccountBook.home(id)) } } catch { notice = Notice(text: "Some of that account’s files could not be deleted. \(error.localizedDescription)") }
        book.accounts.removeAll { $0.id == id }
        if book.currentID == id { book.currentID = nil }
        do { try book.save(); if book.currentID == nil, let next = book.accounts.first { use(next.id) } } catch { problem = error.localizedDescription }
    }

    private func eraseEverythingForATest() {
        #if DEBUG
        for a in ((try? AccountBook.load())?.accounts ?? []) { for n in Secrets.Name.allCases { try? Secrets.write(nil, n, a.id) }; SyncState.forget(a.id); leaveSafari(a.school) }
        try? FileManager.default.removeItem(at: AccountBook.root)
        if let d = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: d) }
        #endif
    }
}
