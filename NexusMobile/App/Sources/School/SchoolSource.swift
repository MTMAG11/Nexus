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
    /// The school asked for a pause. It is given one, and the rest is read another time.
    var wait = false
    /// The grades page did not answer or was not understood. The work is good.
    var gradesFailed = false
    /// The same reading as the extension itself keeps one, when the extension is part of this app.
    var whole: [String: Any]?
    /// The courses' own pages, met while reading.
    var seen: [String: Any]?
    /// Only some of what there is, on purpose: what comes up, or what a reading has found so far. Finding no work in it is no fault.
    var isPart = false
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
@MainActor protocol SchoolSource {
    func read(wantsGrades: Bool) async throws -> SchoolReading
    /// The calendar link and the signed-in pages fail separately, and one that works does not hide that the other did not.
    var isFeed: Bool { get }
}
extension SchoolSource { var isFeed: Bool { false } }

/// The calendar link Schoology gives every student: due dates and titles, no sign-in, no grades.
struct FeedSource: SchoolSource {
    var address: String, zone: TimeZone, now: Date
    var isFeed: Bool { true }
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
    /// There was more than could be read this time. It goes on the next time the app is opened.
    var isUnfinished = false
    /// Not before then: the school asked for a pause.
    var waitUntil: Date?
    /// Kept beside the data, so that a reading ended by iOS, a restart or an update also goes on (2026-12-25: it waited half an hour).
    private static func mark(_ home: URL) -> URL { home.appendingPathComponent("reading-going-on") }
    static func wasBrokenOff(_ home: URL) -> Bool { FileManager.default.fileExists(atPath: mark(home).path) }
    static func note(_ home: URL, goingOn: Bool) { if goingOn { try? Data().write(to: mark(home)) } else { try? FileManager.default.removeItem(at: mark(home)) } }
    var gradesFailed = false
}

extension MobileModel {
    var isConnected: Bool { book.current.map { $0.webSession != nil || $0.usesFeed || $0.kind == .sample } ?? false }

    /// Whether opening the app is a reason to read again.
    var wantsReading: Bool { isConnected && (school.isUnfinished ? school.waitUntil.map { now >= $0 } ?? true : school.lastRead.map { now.timeIntervalSince($0) > 1800 } ?? true) }

    private func sources(_ a: PhoneAccount, inBackground: Bool) -> [SchoolSource] {
        if a.kind == .sample { return [SampleSource(now: now)] }
        var out: [SchoolSource] = []
        if let w = a.webSession, let s = a.school { 
            var full = WebSource(site: SchoolSite(host: s.host), session: w, known: { [weak self] in self?.known ?? [:] })
            let asked = gradesTakenBack
            // A first reading takes minutes: what it finds is shown as it finds it (2026-12-25).
            if !inBackground, known.count < 10 { full.part = { [weak self] r in guard let self, self.school.isReading, self.book.currentID == a.id else { return }; try? self.file(r, isGoingOn: true, asked: asked) } }
            var soon = full; soon.soon = true       // both share one grade report
            if inBackground { soon.atMost = 14; out.append(soon) }
            else if !data.assignments.contains(where: { $0.sources[SyncSource.browserExtension.rawValue] != nil }) { out.append(soon) }
            if !inBackground { out.append(full) }
        }
        if a.usesFeed, let link = Secrets.read(.feed, a.id) { out.append(FeedSource(address: link, zone: schoolZone, now: now)) }
        return out
    }

    /// What was read before and when, for the reader to leave alone while it is fresh.
    private var known: [String: [String: Any]] {
        let iso = ISO8601DateFormatter(); var out: [String: [String: Any]] = [:]
        #if NEXUS_ONE
        let whole = home.map { Reading($0).readBy } ?? [:]             // moved here from elsewhere: the extension has never seen it, so it is read once more
        #endif
        for a in data.assignments { if let id = a.schoologyID, let at = a.school?.checkedAt {
            #if NEXUS_ONE
            guard let by = whole[id] else { continue }
            // An older backup put back holds less than has been read since: that page is read again, as if it had not been.
            let cut = ["…", "..."].contains { a.details.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix($0) }, older = a.details.count + 20 < by.description
            out[id] = ["readBy": older ? 0 : by.by, "cut": cut || older]
            #endif
            out[id, default: [:]].merge(["schoologyId": id, "checkedAt": at.timeIntervalSince1970 * 1000, "due": a.dueDate.map(iso.string) ?? ""]) { $1 }
        } }
        return out
    }

    /// Reads Schoology and files what it says. What is here already stays readable whatever happens. In the background it reads what comes up
    /// first, once, and a failure is left for the next opening to find: nobody is there to sign in.
    func readSchoology(inBackground: Bool = false) async {
        guard let account = book.current, !school.isReading else { return }
        let sources = testSources ?? sources(account, inBackground: inBackground)
        guard !sources.isEmpty else { if account.school != nil { school.problem = .signedOut }; return }
        let reading = UUID(); school.reading = reading; defer { if school.reading == reading { school.reading = nil } }
        let place = home; if !inBackground, let place { SchoolState.note(place, goingOn: true) }
        var problems: [Bool: SchoolProblem] = [:], more = false, noGrades = false       // by whether it was the calendar link
        for s in sources {
            if let p = problems[s.isFeed], p == .signedOut || p == .otherAccount || p == .offline { continue }      // the next way in is the same door
            do {
                for round in 1...4 {    // each round keeps what it found, and the next goes on from there
                    // As the student has it now, which may have changed since the last round.
                    let asked = gradesTakenBack, r = try await s.read(wantsGrades: book.current?.readsGrades == true)
                    guard school.reading == reading, book.currentID == account.id else { return }
                    try file(r, asked: asked); problems[s.isFeed] = nil
                    school.lastRead = now
                    if !s.isFeed { more = r.more; noGrades = r.gradesFailed && book.current?.readsGrades == true }
                    if r.wait { school.waitUntil = now.addingTimeInterval(600) }; if !r.more || r.wait || inBackground || round == 4 { break }
                }
            } catch is CancellationError { return } catch { guard !Task.isCancelled, school.reading == reading, book.currentID == account.id else { return }; problems[s.isFeed] = SchoolProblem(error); if !s.isFeed { more = false } }
        }
        if !inBackground, !more, problems.isEmpty, let place { SchoolState.note(place, goingOn: false) }
        school.isUnfinished = more || inBackground && place.map(SchoolState.wasBrokenOff) == true; school.gradesFailed = noGrades
        if !inBackground { school.problem = problems[false] ?? problems[true] }
    }

    /// Files a reading by what the account says now, not by what it said when the reading began.
    private func file(_ r: SchoolReading, isGoingOn: Bool = false, asked: Int) throws {
        guard let store, let home, var account = book.current else { return }
        if asked != gradesTakenBack { account.readsGrades = false }     // taken back meanwhile, and perhaps given again: these were read for the old yes
        if let who = r.account, who != account.school { throw SchoolProblem.otherAccount }
        if r.feed != nil, !account.usesFeed { return }
        defer { reload(); syncSoon() }                              // also when only a part of it could be saved
        if var work = r.work {
            work.account = r.account
            guard !work.assignments.isEmpty || (r.isPart || work.complete != true) && work.courses?.isEmpty == false else { throw SchoolProblem.failed("Schoology answered, but no schoolwork was found. What was read before is still here.") }
            if !account.readsGrades {                                   // no new scores; what was kept stays as it is
                for i in work.assignments.indices { work.assignments[i].grade = nil }
            }
            try store.mutate { d in
                let runs = d.syncRuns; ExtensionImport.apply(work, to: &d, now: self.now, calendar: self.calendar)
                if isGoingOn { d.syncRuns = runs }              // one reading, one line in the record
            }
        }
        if let feed = r.feed { try store.mutate { d in FeedImporter.apply(feed, to: &d, now: self.now, calendar: self.calendar) } }
        if account.readsGrades, !r.grades.isEmpty, let who = r.account { try keep(r.grades, account: who, in: home) }
        if let s = r.seen, r.account != nil { CoursePages.file(s, in: home, grades: account.readsGrades, at: now); pagesVersion += 1 }
        #if NEXUS_ONE
        if let w = r.whole { try Reading(home).add(w, at: (now.timeIntervalSince1970 * 1000).rounded(), grades: account.readsGrades) }
        #endif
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
        pages.close(); await exchange.stop(); school.reading = nil  // whatever was running belonged to what is being replaced
        func lost() { Task { await SchoolSession.forget(session) } }
        /// An older sign-in of this account. Removed last, when nothing can go wrong with the new one any more.
        var old: UUID?
        if let known = book.accounts.first(where: { $0.school == who && $0.kind != .sample }) {
            if known.id != book.currentID { use(known.id) }
            // Not opened: then nothing may be written, for it would be written into the account that is still open.
            guard book.currentID == known.id else { lost(); return }
            if known.webSession != session { old = known.webSession }
        } else if book.current?.kind == .local, book.current?.school == nil {
            change { d in SharedSync.link(who, in: &d, replica: self.store!.replica, now: self.now) }
        } else {
            guard add(PhoneAccount(kind: .school, name: who.host.replacingOccurrences(of: ".schoology.com", with: ""), school: who)) else { lost(); return }
            change { d in SharedSync.link(who, in: &d, replica: self.store!.replica, now: self.now); SchoolTime.guess(TimeZone.current.identifier, in: &d) }
        }
        // Someone else signed in where another account used to: the sign-in is theirs now, and the other account has none.
        letGo(of: session)
        update { $0.kind = .school; $0.school = who; $0.webSession = session; $0.readsGrades = grades }
        if !grades { dropGradePages() }                             // an account that was here before may have had some
        school.problem = nil
        if let old { await SchoolSession.forget(old) }
        await readSchoology()
    }
    /// Ends the web session. What was read stays until the account is removed.
    func signOut() async {
        guard let w = book.current?.webSession else { return }
        pages.close(); school.reading = nil; update { $0.webSession = nil }
        school.problem = .signedOut      // said at once: erasing takes WebKit a while, and by then another account may be open
        await SchoolSession.forget(w)
    }
    /// Before the pages go: whatever is still being read for the open account may not bring them back.
    private func dropGradePages() { gradesTakenBack += 1; SchoolSession.refuseGrades(); pages.shelf?.forgetGrades(); pagesVersion += 1 }
    /// Stops or starts reading grades. What was recorded is kept unless the student asks for it to be erased.
    func setGrades(_ on: Bool, erase: Bool = false) {
        update { $0.readsGrades = on; if erase { $0.gradesErased = (now.timeIntervalSince1970 * 1000).rounded() } }
        if !on { dropGradePages() }
        guard erase, let home else { return }
        do {
            try DeviceExchange.shareGrades(false, home: home)
            guard GradeShare.erase(in: home.appendingPathComponent("Grades")), DeviceExchange.eraseExtensionGrades(home: home) else { throw StoreError("The file could not be removed.") }
            for i in (try? FileManager.default.contentsOfDirectory(at: home.appendingPathComponent("Grades"), includingPropertiesForKeys: nil)) ?? [] { try FileManager.default.removeItem(at: i) }
            #if NEXUS_ONE
            try Reading(home).forgetGrades()
            #endif
            try store?.mutate { d in for i in d.assignments.indices { d.assignments[i].school?.grade = nil; d.assignments[i].school?.gradeAt = nil } }
        } catch { notice = Notice(text: "Your grades could not be erased. \(error.localizedDescription)") }
        reload(); syncSoon()
    }
}
