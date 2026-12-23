import SwiftUI
import Observation
import NexusCore

enum AppTab: String, CaseIterable { case today, tasks, calendar, courses }

/// What the screens show and what they may ask for. Rules live in NexusCore; this only holds the state and passes requests on.
@MainActor @Observable final class MobileModel {
    private(set) var data = AppData()
    /// Worked out once per change, not once per row.
    private(set) var work: [WorkEntry] = []
    private(set) var day = DaySnapshot.make(AppData(), now: Date(), calendar: .current)
    private(set) var grades: [String: CourseGrade] = [:]
    private(set) var gradesAt: Date?
    private(set) var now = Launch.now ?? Date()
    private(set) var book = AccountBook()
    /// Set when saved data is there and cannot be opened. Nothing is written over it.
    private(set) var problem: String?
    private(set) var picturesVersion = 0
    @ObservationIgnored private(set) var store: Store?
    @ObservationIgnored private(set) var home: URL?
    @ObservationIgnored let exchange = ExchangeRunner()
    @ObservationIgnored let reminders = Reminders()
    /// Unit tests put their own school or folder here.
    @ObservationIgnored var testSources: [SchoolSource]?
    @ObservationIgnored var transport: SyncTransport?

    var tab = AppTab.today
    var courseToOpen: UUID?
    var notice: Notice?
    /// Another clock than the school's, while travelling.
    var showsLocalTime = false
    var school = SchoolState()
    var sync = SyncState()

    struct Notice: Identifiable { let id = UUID(); var text: String; var undo: UndoChange? }

    init() {
        if let z = Launch.value("zone").flatMap(TimeZone.init(identifier:)) { setenv("TZ", z.identifier, 1); tzset(); NSTimeZone.resetSystemTimeZone(); NSTimeZone.default = z }
        AppPaths.productName = "Nexus"; AppPaths.replicaPrefix = "phone"
        reminders.start(); AccountBook.clearCopies()
        if Launch.has("reset") { eraseEverythingForATest() }
        do { book = try AccountBook.load(); if let a = book.current { try open(a) } } catch { problem = "\(error.localizedDescription)" }
        if book.current == nil, problem == nil, let s = Launch.value("sample").flatMap(SampleData.Scene.init) { startSample(s); if let t = Launch.value("theme") { change { var l = $0.preferences.look ?? LookState(); l.theme = t; $0.preferences.look = l } } }
    }

    // MARK: Clocks

    var schoolZone: TimeZone { EventClock.zone(data) }
    var travelling: Bool { schoolZone.secondsFromGMT(for: now) != TimeZone.current.secondsFromGMT(for: now) }
    var clock: CalendarClock { CalendarClock(zone: showsLocalTime && travelling ? .current : schoolZone, now: now) }
    /// Days and deadlines are always the school's.
    var calendar: Calendar { var c = Calendar.current; c.timeZone = schoolZone; return c }
    var today: LocalDate { LocalDate(now, zone: schoolZone) }

    func tick() {
        guard Launch.now == nil else { return }
        let d = Date(); guard Int(d.timeIntervalSince1970 / 60) != Int(now.timeIntervalSince1970 / 60) else { return }
        now = d
        if store?.readClock() == true { data = store!.data }
        derive()
    }
    private func derive() {
        work = WorkList.items(data, now: now, calendar: calendar)
        day = DaySnapshot.make(data, now: now, calendar: calendar)
    }
    func reload() {
        guard let store, let home else { return }
        data = store.data
        let g = DeviceExchange.grades(home: home, account: data.syncLink?.account)
        grades = g?.courses ?? [:]; gradesAt = g.map { Date(timeIntervalSince1970: $0.at / 1000) }
        picturesVersion += 1
        derive(); reminders.plan(self)
    }

    // MARK: Changes

    /// Makes a change and, when it has a name, offers to take it back.
    @discardableResult func change(_ name: String? = nil, _ body: (inout AppData) -> Void) -> Bool {
        guard let store else { return false }
        let before = store.data
        do { try store.mutate { body(&$0) } } catch { notice = Notice(text: "That could not be saved. \(error.localizedDescription)"); return false }
        data = store.data; derive()
        if let name { let u = UndoChange(before: before, after: store.data); if !u.isEmpty { notice = Notice(text: name, undo: u) } }
        syncSoon(); reminders.plan(self)
        return true
    }
    func undo() {
        guard let u = notice?.undo else { return }
        notice = nil
        change { u.revert(&$0) }
    }

    func entry(_ ref: WorkEntry.Ref) -> WorkEntry? { work.first { $0.id == ref } }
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
    func move(_ id: UUID, to day: LocalDate) {
        guard let t = data.tasks.first(where: { $0.id == id }) else { return }
        if t.dueDate == nil { change("Moved") { d in if let i = d.tasks.firstIndex(where: { $0.id == id }) { d.tasks[i].dueDate = DueDate.dateOnly(day); d.tasks[i].hasTime = false } } }
        else { let from = DueDate.day(t.dueDate!, hasTime: t.hasTime, calendar: calendar); change("Moved") { TaskActions.move(id, days: from.days(until: day), minutes: 0, in: &$0, now: self.now) } }
    }

    func course(_ id: UUID?) -> Course? { id.flatMap { i in data.courses.first { $0.id == i } } }
    var courses: [Course] {
        data.courses.filter { !$0.archived && $0.hidden != true }.sorted { a, b in
            if (a.pinned == true) != (b.pinned == true) { return a.pinned == true }
            if a.order != b.order { return (a.order ?? .max) < (b.order ?? .max) }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }
    func grade(_ c: Course) -> CourseGrade? { (c.schoologyIDs ?? []).lazy.compactMap { self.grades[$0] }.first }

    // MARK: Accounts

    private func open(_ a: PhoneAccount) throws {
        let home = try AccountBook.openHome(a.id)
        AppPaths.home = home
        let s = try Store(url: home.appendingPathComponent("nexus.sqlite"))
        store = s; self.home = home; showsLocalTime = false; notice = nil
        school = SchoolState(); school.lastRead = s.data.syncRuns.filter { $0.status != .failed }.map(\.date).max(); sync = SyncState(); sync.load(a)
        reload()
    }
    /// An exchange belongs to the account it began with, so that account stays open until it has really ended. Switching ends it first.
    func use(_ id: UUID) {
        if exchange.isBusy { Task { await exchange.stop(); use(id) }; return }
        guard let a = book.accounts.first(where: { $0.id == id }), id != book.currentID else { return }
        do { try open(a); book.currentID = id; try book.save(); tab = .today; Task { await syncDevices() } } catch { notice = Notice(text: "That account could not be opened. \(error.localizedDescription)"); if let old = book.current { try? open(old) } }
    }
    @discardableResult func add(_ a: PhoneAccount) -> Bool {
        guard !exchange.isBusy else { notice = Notice(text: "Still exchanging with your devices. Try again in a moment."); return false }
        do { try open(a); book.accounts.append(a); book.currentID = a.id; try book.save(); return true } catch { problem = error.localizedDescription; return false }
    }
    func update(_ body: (inout PhoneAccount) -> Void) {
        guard let i = book.accounts.firstIndex(where: { $0.id == book.currentID }) else { return }
        body(&book.accounts[i]); do { try book.save() } catch { notice = Notice(text: "That could not be saved.") }
    }
    func startLocal() { if add(PhoneAccount(kind: .local, name: "My school")) { change { $0.preferences.schoolTimeZone = TimeZone.current.identifier } } }
    func startSample(_ scene: SampleData.Scene = .busy) {
        var a = PhoneAccount(kind: .sample, name: "Sample student"); a.school = SampleData.account; a.readsGrades = true
        guard add(a), let store, let home else { return }
        do {
            try SampleData.fill(store, scene: scene, now: now)
            if scene != .empty, let bytes = try? JSONEncoder().encode(SampleData.grades(now: now)) { GradeShare.stage(bytes, account: SampleData.account, inbox: home.appendingPathComponent("Inbox")); GradeShare.drain(inbox: home.appendingPathComponent("Inbox"), linked: SampleData.account, into: home.appendingPathComponent("Grades")) }
            school.lastRead = now; reload()
        } catch { problem = error.localizedDescription }
    }
    /// Removes an account's data from this phone: its folder, its secrets and its web session.
    func remove(_ id: UUID) async {
        if book.currentID == id { school.reading = nil; await exchange.stop() }
        guard let a = book.accounts.first(where: { $0.id == id }) else { return }
        if book.currentID == id { store = nil; home = nil; AppPaths.home = nil; data = AppData(); grades = [:]; derive(); reminders.plan(self) }
        for n in Secrets.Name.allCases { try? Secrets.write(nil, n, id) }
        SyncState.forget(id)
        if let w = a.webSession { await SchoolSession.forget(w) }
        AccountBook.clearCopies(); try? FileManager.default.removeItem(at: AccountBook.home(id))
        book.accounts.removeAll { $0.id == id }
        if book.currentID == id { book.currentID = nil }
        do { try book.save(); if book.currentID == nil, let next = book.accounts.first { use(next.id) } } catch { problem = error.localizedDescription }
    }

    private func eraseEverythingForATest() {
        #if DEBUG
        for a in ((try? AccountBook.load())?.accounts ?? []) { for n in Secrets.Name.allCases { try? Secrets.write(nil, n, a.id) }; SyncState.forget(a.id) }
        try? FileManager.default.removeItem(at: AccountBook.root)
        if let d = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: d) }
        #endif
    }
}
