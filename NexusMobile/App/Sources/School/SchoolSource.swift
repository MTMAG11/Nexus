import Foundation
import NexusCore

/// What one reading of Schoology found.
struct SchoolReading {
    /// Whose pages these were, as the pages themselves say. Nil for the calendar link, which names nobody.
    var account: SyncAccount?
    var work: ImportPayload?
    var feed: ParsedFeed?
    var grades: [String: ReadGrade] = [:]
    /// Time ran out first: what is here is good, and there is more to read.
    var more = false
    struct ReadGrade: Decodable { var period: String; var letter: String; var pct: Double? }
}

/// Why nothing could be read, in the terms the screens use.
enum SchoolProblem: Error, Equatable {
    case signedOut, offline, otherAccount, failed(String)
    var title: String {
        switch self { case .signedOut: "Signed out of Schoology"; case .offline: "You’re offline"; case .otherAccount: "Signed in as someone else"; case .failed: "Schoology could not be read" }
    }
    var text: String {
        switch self {
        case .signedOut: "What was read before is still here. Sign in again to update it."
        case .offline: "Showing what was read before. Your changes are saved on this phone."
        case .otherAccount: "Nothing was changed. Sign in with the account this data belongs to, or add the other one in Settings."
        case .failed(let why): why
        }
    }
    init(_ e: Error) {
        if let p = e as? SchoolProblem { self = p; return }
        let n = e as NSError
        let offline = [NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost, NSURLErrorTimedOut, NSURLErrorDataNotAllowed, NSURLErrorInternationalRoamingOff]
        self = n.domain == NSURLErrorDomain && offline.contains(n.code) ? .offline : .failed("What was read before is still here. " + (e is StoreError ? e.localizedDescription : ""))
    }
}

/// One way of getting schoolwork. The app does not know which it is using: a signed-in page, the calendar link, or invented data for tests. The
/// official API would be another, if a school ever grants it.
@MainActor protocol SchoolSource { func read(wantsGrades: Bool) async throws -> SchoolReading }

/// The calendar link Schoology gives every student: due dates and titles, no sign-in, no grades.
struct FeedSource: SchoolSource {
    var address: String, zone: TimeZone, now: Date
    func read(wantsGrades: Bool) async throws -> SchoolReading {
        guard let url = FeedFetcher.normalize(address) else { throw StoreError("That is not a calendar link.") }
        return SchoolReading(feed: try ICalParser.parse(try await FeedFetcher.fetch(url), now: now, localZone: zone))
    }
}

/// The invented school. `-school offline|expired|slow|other` makes it answer badly, for tests.
struct SampleSource: SchoolSource {
    var now: Date
    func read(wantsGrades: Bool) async throws -> SchoolReading {
        switch Launch.value("school") {
        case "offline": throw SchoolProblem.offline
        case "expired": throw SchoolProblem.signedOut
        case "other": return SchoolReading(account: SyncAccount(host: SampleData.account.host, userId: "999"), work: SampleData.payload(now: now))
        case "slow": try await Task.sleep(for: .seconds(4))
        default: try await Task.sleep(for: .milliseconds(300))
        }
        return SchoolReading(account: SampleData.account, work: SampleData.payload(now: now))
    }
}

struct SchoolState {
    /// The reading going on, if any. One that another account, a sign-out or a new sign-in has overtaken no longer counts.
    var reading: UUID?
    var isReading: Bool { reading != nil }
    var problem: SchoolProblem?
    var lastRead: Date?
}

extension MobileModel {
    var isConnected: Bool { book.current.map { $0.webSession != nil || $0.usesFeed || $0.kind == .sample } ?? false }

    private func sources(_ a: PhoneAccount) -> [SchoolSource] {
        if a.kind == .sample { return [SampleSource(now: now)] }
        var out: [SchoolSource] = []
        if let w = a.webSession, let s = a.school { 
            let full = WebSource(site: SchoolSite(host: s.host), session: w, known: { [weak self] in self?.known ?? [:] }); var soon = full; soon.soon = true
            if !data.assignments.contains(where: { $0.sources[SyncSource.browserExtension.rawValue] != nil }) { out.append(soon) }
            out.append(full)
        }
        if a.usesFeed, let link = Secrets.read(.feed, a.id) { out.append(FeedSource(address: link, zone: schoolZone, now: now)) }
        return out
    }

    /// What was read before and when, for the reader to leave alone while it is fresh.
    private var known: [String: [String: Any]] {
        let iso = ISO8601DateFormatter(); var out: [String: [String: Any]] = [:]
        for a in data.assignments { if let id = a.schoologyID, let at = a.school?.checkedAt { out[id] = ["schoologyId": id, "checkedAt": at.timeIntervalSince1970 * 1000, "due": a.dueDate.map(iso.string) ?? ""] } }
        return out
    }

    /// Reads Schoology and files what it says. What is here already stays readable whatever happens.
    func readSchoology() async {
        guard let account = book.current, !school.isReading else { return }
        let sources = testSources ?? sources(account)
        guard !sources.isEmpty else { if account.school != nil { school.problem = .signedOut }; return }
        let reading = UUID(); school.reading = reading; defer { if school.reading == reading { school.reading = nil } }
        var problem: SchoolProblem?
        for s in sources {
            do {
                for _ in 0..<4 {        // each round keeps what it found, and the next goes on from there
                    let r = try await s.read(wantsGrades: account.readsGrades)
                    guard school.reading == reading, book.currentID == account.id else { return }
                    try file(r); problem = nil
                    school.lastRead = now
                    if !r.more { break }
                }
            } catch is CancellationError { return } catch { guard school.reading == reading, book.currentID == account.id else { return }; problem = SchoolProblem(error) }
        }
        school.problem = problem
    }

    /// Files a reading by what the account says now, not by what it said when the reading began.
    private func file(_ r: SchoolReading) throws {
        guard let store, let home, let account = book.current else { return }
        if let who = r.account, who != account.school { throw SchoolProblem.otherAccount }
        if r.feed != nil, !account.usesFeed { return }
        if var work = r.work {
            work.account = r.account
            guard !work.assignments.isEmpty || work.complete != true && work.courses?.isEmpty == false else { throw SchoolProblem.failed("Schoology answered, but no schoolwork was found. What was read before is still here.") }
            if !account.readsGrades {                                   // no new scores; what was kept stays as it is
                for i in work.assignments.indices { work.assignments[i].grade = nil }
            }
            try store.mutate { d in ExtensionImport.apply(work, to: &d, now: self.now, calendar: self.calendar) }
        }
        if let feed = r.feed { try store.mutate { d in FeedImporter.apply(feed, to: &d, now: self.now, calendar: self.calendar) } }
        if account.readsGrades, !r.grades.isEmpty, let who = r.account { try keep(r.grades, account: who, in: home) }
        reload(); syncSoon()
    }

    /// Adds this reading to what was recorded before. A course that is not in it keeps what it had.
    private func keep(_ read: [String: SchoolReading.ReadGrade], account: SyncAccount, in home: URL) throws {
        let folder = home.appendingPathComponent("Grades"), ms = (now.timeIntervalSince1970 * 1000).rounded()
        let held = GradeShare.read(in: folder), file = folder.appendingPathComponent("grades.json")
        if held == nil, FileManager.default.fileExists(atPath: file.path) {     // there, and not readable: set aside, never written over
            try FileManager.default.moveItem(at: file, to: folder.appendingPathComponent("unreadable-\(Int(ms)).json"))
        }
        var snap = held ?? GradeSnapshot(v: 1, at: ms, courses: [:], account: account)
        // The record first: every point drawn so far, then what is new now.
        var record = (held?.courses ?? [:]).flatMap { id, c in c.series.compactMap { $0.count == 2 ? GradeReading(course: id, period: "", letter: "", pct: $0[1], at: $0[0]) : nil } }
        let known = try GradeHistory.read(in: folder); if !known.isEmpty { record = [] }
        for (id, g) in read where snap.courses[id].map({ $0.letter != g.letter.uppercased() || $0.pct != g.pct || $0.period != g.period }) ?? true { record.append(GradeReading(course: id, period: g.period, letter: g.letter, pct: g.pct, at: ms)) }
        try GradeHistory.add(record, in: folder)
        for (id, g) in read {
            var series = snap.courses[id]?.series ?? []
            if let p = g.pct, series.last?.last != p { series.append([ms, p]) }
            snap.courses[id] = CourseGrade(period: g.period, letter: g.letter, pct: g.pct, at: ms, src: "schoology", series: series, changes: snap.courses[id]?.changes ?? [])
        }
        snap.at = ms; snap.account = account
        let inbox = home.appendingPathComponent("Inbox")
        guard GradeShare.stage(try JSONEncoder().encode(snap), account: account, inbox: inbox), GradeShare.drain(inbox: inbox, linked: account, into: folder) else { throw StoreError("The grades could not be saved.") }
    }

    /// After signing in: this phone's data, if it had no school yet, becomes that account's; another person's goes in its own place.
    func connect(_ who: SyncAccount, session: UUID, grades: Bool) async {
        await exchange.stop(); school.reading = nil                 // whatever was running belonged to what is being replaced
        if let known = book.accounts.first(where: { $0.school == who && $0.kind != .sample }) {
            use(known.id); if let old = known.webSession, old != session { await SchoolSession.forget(old) }
        } else if book.current?.kind == .local, book.current?.school == nil {
            change { d in SharedSync.link(who, in: &d, replica: self.store!.replica, now: self.now) }
        } else {
            guard add(PhoneAccount(kind: .school, name: who.host.replacingOccurrences(of: ".schoology.com", with: ""), school: who)) else { return }
            change { d in SharedSync.link(who, in: &d, replica: self.store!.replica, now: self.now); if d.preferences.schoolTimeZone == nil { d.preferences.schoolTimeZone = TimeZone.current.identifier } }
        }
        update { $0.kind = .school; $0.school = who; $0.webSession = session; $0.readsGrades = grades }
        school.problem = nil
        await readSchoology()
    }
    /// Ends the web session. What was read stays until the account is removed.
    func signOut() async {
        guard let w = book.current?.webSession else { return }
        school.reading = nil; update { $0.webSession = nil }
        await SchoolSession.forget(w)
        school.problem = .signedOut
    }
    /// Stops or starts reading grades. What was recorded is kept unless the student asks for it to be erased.
    func setGrades(_ on: Bool, erase: Bool = false) {
        update { $0.readsGrades = on }
        guard erase, let home else { return }
        do {
            try DeviceExchange.shareGrades(false, home: home)
            guard GradeShare.erase(in: home.appendingPathComponent("Grades")) else { throw StoreError("The file could not be removed.") }
            for i in (try? FileManager.default.contentsOfDirectory(at: home.appendingPathComponent("Grades"), includingPropertiesForKeys: nil)) ?? [] { try FileManager.default.removeItem(at: i) }
            try store?.mutate { d in for i in d.assignments.indices { d.assignments[i].school?.grade = nil; d.assignments[i].school?.gradeAt = nil } }
        } catch { notice = Notice(text: "Your grades could not be erased. \(error.localizedDescription)") }
        reload(); syncSoon()
    }
}
