import Foundation
import NexusCore

/// What one reading of Schoology found.
struct SchoolReading {
    /// Whose pages these were, as the pages themselves say. Nil for the calendar link, which names nobody.
    var account: SyncAccount?
    var work: ImportPayload?
    var feed: ParsedFeed?
    var grades: [String: ReadGrade] = [:]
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
    var isReading = false
    var problem: SchoolProblem?
    var lastRead: Date?
}

extension MobileModel {
    var isConnected: Bool { book.current.map { $0.webSession != nil || $0.usesFeed || $0.kind == .sample } ?? false }

    private func sources(_ a: PhoneAccount) -> [SchoolSource] {
        if a.kind == .sample { return [SampleSource(now: now)] }
        var out: [SchoolSource] = []
        if let w = a.webSession, let s = a.school { out.append(WebSource(site: SchoolSite(host: s.host), session: w)) }
        if a.usesFeed, let link = Secrets.read(.feed, a.id) { out.append(FeedSource(address: link, zone: schoolZone, now: now)) }
        return out
    }

    /// Reads Schoology and files what it says. What is here already stays readable whatever happens.
    func readSchoology() async {
        guard let account = book.current, !school.isReading else { return }
        let sources = sources(account)
        guard !sources.isEmpty else { if account.school != nil { school.problem = .signedOut }; return }
        school.isReading = true; defer { school.isReading = false }
        var problem: SchoolProblem?
        for s in sources {
            do {
                let r = try await s.read(wantsGrades: account.readsGrades)
                guard book.currentID == account.id else { return }                 // changed accounts while it was reading
                try file(r, for: account)
                school.lastRead = now
            } catch is CancellationError { return } catch { guard book.currentID == account.id else { return }; problem = SchoolProblem(error) }
        }
        school.problem = problem
    }

    private func file(_ r: SchoolReading, for account: PhoneAccount) throws {
        guard let store, let home else { return }
        if let who = r.account, who != account.school { throw SchoolProblem.otherAccount }
        if var work = r.work {
            work.account = r.account
            guard !work.assignments.isEmpty else { throw SchoolProblem.failed("Schoology answered, but no schoolwork was found. What was read before is still here.") }
            try store.mutate { d in ExtensionImport.apply(work, to: &d, now: self.now, calendar: self.calendar) }
        }
        if let feed = r.feed { try store.mutate { d in FeedImporter.apply(feed, to: &d, now: self.now, calendar: self.calendar) } }
        if account.readsGrades, !r.grades.isEmpty, let who = r.account { try keep(r.grades, account: who, in: home) }
        reload(); sync.changed(self)
    }

    /// Adds this reading to what was recorded before. A course that is not in it keeps what it had.
    private func keep(_ read: [String: SchoolReading.ReadGrade], account: SyncAccount, in home: URL) throws {
        let folder = home.appendingPathComponent("Grades"), ms = (now.timeIntervalSince1970 * 1000).rounded()
        var snap = GradeShare.read(in: folder) ?? GradeSnapshot(v: 1, at: ms, courses: [:], account: account)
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
        await exchangeToEnd(); guard !sync.isRunning else { school.problem = .failed("Your devices were still exchanging. Sign in again."); await SchoolSession.forget(session); return }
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
        update { $0.webSession = nil }
        await SchoolSession.forget(w)
        school.problem = .signedOut
    }
    func setGrades(_ on: Bool) {
        update { $0.readsGrades = on }
        if !on, let home { GradeShare.erase(in: home.appendingPathComponent("Grades")); try? DeviceExchange.shareGrades(false, home: home); reload(); sync.changed(self) }
    }
}
