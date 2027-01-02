import Foundation
import NexusCore

/// Nexus without a screen. A program in another language says what the student did and is told what to show, in words that are ready to be drawn: every rule, date and
/// sentence is worked out here, once, by the core that the Mac and the iPhone run. One engine is used by one program.
@CoreActor public final class Engine {
    let host: HostCalls, root: URL, device: String
    var book = HostAccounts()
    var store: Store?, home: URL?
    var work: [WorkEntry] = [], filed: [WorkEntry] = [], day = DaySnapshot.make(AppData(), now: Date(), calendar: .current)
    var grades: [String: CourseGrade] = [:], gradesAt: Date?
    var room = SchoolRoom()
    var math: GradeMath?, presets: SchoolPresets?
    /// The days last found in a school's calendar, until some of them are taken.
    var foundDays: [SchoolCalendarDay] = [], foundLink: String?
    /// Tests answer in the calendar link's place.
    var feedFetch: (@Sendable (URL) async throws -> String)?
    /// Rises with every change to what is kept, whoever made it.
    var revision = 0
    var undoes: UndoChange?, notice: String?, news: String?
    /// What could not be done since the start, by the word that was asked and nothing else (`trouble`).
    var refusals: [String: Int] = [:]
    /// The system's appearance, as the program last said.
    var dark = false
    /// What is being tried in Studio, while it is open.
    var studio: StudioRun?
    var locale: Locale
    private let fixedNow: Date?
    var now: Date { fixedNow ?? Date() }
    private var minute = 0
    /// The account's keys are being changed: nothing is shared for that moment.
    var isChanging = false
    let exchange = ExchangeRunner(), introductions = Introductions(), watch = ExchangeWatch()
    /// What the service last showed, so that taking one asks nothing again, and feedback that is not sent yet.
    var shown: [Community.Theme] = [], schools: [Community.School] = [], entry: Community.Entry?, draft: Feedback?
    /// The student's devices through their Google Drive, by the name they are kept under here; the program's own numbers at Google; a sign-in that is open in the browser.
    var driveBook: [UUID: DriveDevices] = [:], googleApp: GoogleApp?, googleBySystem = false, signingIn: GoogleSignIn?
    /// Google Calendar of the account that is open.
    var daysBook: (id: UUID, days: GoogleCalendars)?, signingInDays: GoogleSignIn?
    var exportBook: (id: UUID, out: GoogleExport)?, signingInExport: GoogleSignIn?, exportLooked = Date.distantPast
    var report: DeviceExchange.Report?, sharingProblem: String?, partner: Device?

    var data: AppData { store?.data ?? AppData() }

    /// `root` is this program's own folder. `now` stops the clock, for tests and pictures.
    public init(root: URL, device: String, host: HostCalls, product: String = "Nexus", prefix: String = "win", zone: String? = nil, locale: String? = nil, now: Date? = nil) throws {
        self.root = root; self.host = host; self.device = device; fixedNow = now
        self.locale = locale.map(Locale.init(identifier:)) ?? .current
        // The open Foundation does not always find the system's zone by itself.
        if let z = zone.flatMap(TimeZone.init(identifier:)) { SystemZone.current = z }
        AppPaths.productName = product; AppPaths.replicaPrefix = prefix; HostSecrets.keeper = host.secrets
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true); FilePermissions.restrict(root)
        // Something that is there and cannot be read is not the same as nothing: it is never written over.
        if FileManager.default.fileExists(atPath: bookFile.path) { book = try JSONDecoder().decode(HostAccounts.self, from: Data(contentsOf: bookFile)) }
        if let a = book.current { try open(a); enterSchool() }
        derive()
    }

    // MARK: Accounts

    private var bookFile: URL { root.appendingPathComponent("accounts.json") }
    func folder(of id: UUID) -> URL { root.appendingPathComponent("Accounts", isDirectory: true).appendingPathComponent(id.uuidString, isDirectory: true) }
    func saveBook() throws { try JSONEncoder().encode(book).write(to: bookFile, options: .atomic); FilePermissions.restrict(bookFile) }
    func edit(_ id: UUID?, _ body: (inout HostAccount) -> Void) throws { guard let i = book.accounts.firstIndex(where: { $0.id == id }) else { return }; body(&book.accounts[i]); try saveBook() }

    private func open(_ a: HostAccount) throws {
        let h = folder(of: a.id); try FilePermissions.createPrivateDirectory(h); AppPaths.home = h
        let s = try Store(url: h.appendingPathComponent("nexus.sqlite"))
        try FullRestore.recover(s, home: h)                  // a restore that was broken off is finished or undone before anything is shown
        try? DeviceExchange.settle(s, home: h)
        store = s; home = h; studio = nil; undoes = nil; notice = nil; report = nil; sharingProblem = nil; partner = nil; foundDays = []; foundLink = nil
        introductions.clear(); introductions.ask(secret(.join, a.id).flatMap(JoinRequest.init(text:)))
        reload()
    }
    func add(_ a: HostAccount) async throws {
        await exchange.stop(); let old = book
        do { try open(a); book.accounts.append(a); book.currentID = a.id; try saveBook(); enterSchool() }
        catch { book = old; try? FileManager.default.removeItem(at: folder(of: a.id)); if let c = old.current { try open(c) } else { close() }; throw error }
    }
    func use(_ id: UUID) async throws {
        guard id != book.currentID, let a = book.accounts.first(where: { $0.id == id }) else { return }
        await exchange.stop(); let old = book.current
        do { try open(a); book.currentID = id; try saveBook(); enterSchool() } catch { if let old { try open(old) } else { close() }; throw error }
    }
    func remove(_ id: UUID) async throws {
        guard book.accounts.contains(where: { $0.id == id }) else { return }
        await exchange.stop()
        if daysBook?.id == id { daysBook?.days.close(); daysBook = nil }; if exportBook?.id == id { exportBook?.out.exporter.close(); exportBook = nil }; if book.currentID == id { close(); book.currentID = nil }
        if let s = book.accounts.first(where: { $0.id == id })?.session { let h = host; DispatchQueue.global(qos: .utility).async { _ = try? h.call("school.forget", s, Data()) } }
        await leaveDrive(id); let shared = book.accounts.contains { $0.id != id && secret(.drive, $0.id) == id.uuidString }      // another account here still shares with those devices
        for n in Secret.allCases where n != .ring || !shared { try keep(nil, n, id) }
        if FileManager.default.fileExists(atPath: folder(of: id).path) { try FileManager.default.removeItem(at: folder(of: id)) }
        book.accounts.removeAll { $0.id == id }; try saveBook()
        if book.currentID == nil, let next = book.accounts.first { try await use(next.id) }
    }
    private func close() { store = nil; home = nil; AppPaths.home = nil; undoes = nil; grades = [:]; introductions.clear(); derive() }

    enum Secret: String, CaseIterable { case pairing, join, folder, feed, account, drive, ring, days, export, creator }
    /// Kept by the program around the engine, on every system: never in a keychain the engine finds by itself.
    private func place(_ n: Secret, _ id: UUID) -> String { "nexus.\(n.rawValue)-\(id.uuidString)" }
    func secret(_ n: Secret, _ id: UUID? = nil) -> String? { (id ?? book.currentID).flatMap { (try? host.secrets.read(place(n, $0))) ?? nil } }
    func keep(_ v: String?, _ n: Secret, _ id: UUID) throws { try host.secrets.write(place(n, id), v) }

    // MARK: Clocks

    var zone: TimeZone { EventClock.zone(data) }
    var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = zone; c.locale = locale; return c }
    var today: LocalDate { LocalDate(now, zone: zone) }
    var weekStart: Int { let c = Calendar.current.firstWeekday; return locale.region?.identifier == "US" ? 1 : c }

    func derive() {
        work = WorkList.items(data, now: now, calendar: calendar); filed = WorkList.filed(data, now: now, calendar: calendar)
        day = DaySnapshot.make(data, now: now, calendar: calendar); minute = Int(now.timeIntervalSince1970 / 60); revision += 1
    }
    func reload() {
        let g = home.flatMap { DeviceExchange.grades(home: $0, account: data.syncLink?.account) }
        grades = g?.courses ?? [:]; gradesAt = g.map { Date(timeIntervalSince1970: $0.at / 1000) }; derive(); exportBook?.out.exporter.soon()
    }
    /// The minute has turned: what is overdue, or on now, may be something else.
    func tick() { if Int(now.timeIntervalSince1970 / 60) != minute { store?.readClock(); derive() } }

    // MARK: Changes

    /// Makes a change and, when it has a name, offers to take it back.
    func change(_ name: String? = nil, _ body: (inout AppData) throws -> Void) throws {
        guard let store else { throw StoreError("No account is open.") }
        let before = store.data
        try store.mutate { try body(&$0) }
        derive(); exportBook?.out.exporter.soon()
        if let name { let u = UndoChange(before: before, after: store.data); if !u.isEmpty { undoes = u; notice = name } }
    }
    func undo() throws { guard let u = undoes else { return }; undoes = nil; notice = nil; try change { u.revert(&$0) } }

    func course(_ id: UUID?) -> Course? { id.flatMap { i in data.courses.first { $0.id == i } } }
    var courses: [Course] {
        data.courses.filter { !$0.archived && $0.hidden != true }.sorted { a, b in
            if (a.pinned == true) != (b.pinned == true) { return a.pinned == true }
            if a.order != b.order { return (a.order ?? .max) < (b.order ?? .max) }
            return a.name.compare(b.name, options: [.caseInsensitive, .numeric]) == .orderedAscending
        }
    }
    func grade(_ c: Course) -> CourseGrade? { c.sections.lazy.compactMap { self.grades[$0] }.first }
    func entry(_ r: WorkEntry.Ref) -> WorkEntry? { work.first { $0.id == r } ?? filed.first { $0.id == r } }

    // MARK: Being asked

    /// One question, one answer, both JSON. An answer always has `ok`; a refusal says why in `error`, in words for the student.
    public func handle(_ message: Data) async -> Data {
        var out: Answer, asked = ""
        do {
            guard let o = try JSONSerialization.jsonObject(with: message) as? Answer, let what = o["do"] as? String else { throw StoreError("That could not be read.") }
            asked = String(what.filter { $0.isASCII && ($0.isLetter || $0 == ".") }.prefix(24))
            if let d = Ask(o).flag("dark") { dark = d }
            tick(); out = try await reply(what, Ask(o)); out["ok"] = true
        } catch { if refusals.count < 40 || refusals[asked] != nil { refusals[asked, default: 0] += 1 }; out = ["ok": false, "error": (error as? StoreError)?.message ?? Self.words(error)] }
        out["revision"] = revision
        if let n = notice { out["notice"] = answer(["text": n, "undo": undoes != nil]); notice = nil } else if let n = news { out["notice"] = answer(["text": n, "undo": false]); news = nil }
        return (try? JSONSerialization.data(withJSONObject: out, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data(#"{"ok":false,"error":"The answer could not be written."}"#.utf8)
    }
    private static func words(_ e: Error) -> String { if case HostCalls.Failure.failed(let t) = e { return t }; return e.localizedDescription }
}
