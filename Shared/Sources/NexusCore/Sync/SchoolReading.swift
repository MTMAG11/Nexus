import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// What one reading of Schoology found, whichever device ran the page readers (reader.js).
public struct SchoolReading {
    /// Whose pages these were, as the pages themselves say. Nil for the calendar link, which names nobody.
    public var account: SyncAccount?
    public var work: ImportPayload?
    public var feed: ParsedFeed?
    public var grades: [String: ReadGrade] = [:]
    /// Time ran out first: what is here is good, and there is more to read.
    public var more = false
    /// The school asked for a pause. It is given one, and the rest is read another time.
    public var wait = false
    /// The grades page did not answer or was not understood. The work is good.
    public var gradesFailed = false
    /// The same reading as the extension itself keeps one, when the extension is part of this app.
    public var whole: [String: Any]?
    /// The courses' own pages, met while reading.
    public var seen: [String: Any]?
    /// The grade report, for the next round of the same reading.
    public var report: Any?
    /// Only some of what there is, on purpose: what comes up, or what a reading has found so far. Finding no work in it is no fault.
    public var isPart = false
    public struct ReadGrade: Codable { public var period: String, letter: String, pct: Double?; public init(period: String, letter: String, pct: Double?) { self.period = period; self.letter = letter; self.pct = pct } }
    public init(account: SyncAccount? = nil, work: ImportPayload? = nil, feed: ParsedFeed? = nil, grades: [String: ReadGrade] = [:]) { self.grades = grades; self.account = account; self.work = work; self.feed = feed }

    /// The answer of reader.js.
    public init(answer o: [String: Any], host: String, isPart: Bool) throws {
        guard let id = o["user"] as? String, !id.isEmpty else { throw SchoolProblem.signedOut }
        switch o["status"] as? String {
        case "login": throw SchoolProblem.signedOut
        case "no-courses": throw SchoolProblem.failed("No courses were found on this account.")
        default: break
        }
        guard let p = o["payload"], !(p is NSNull) else { throw SchoolProblem.failed("The pages were not understood.") }
        self.init(account: SyncAccount(host: host, userId: id), work: try ExtensionImport.decode(JSONSerialization.data(withJSONObject: p)))
        more = o["more"] as? Bool == true; wait = o["slow"] as? Bool == true; gradesFailed = o["gradesFailed"] as? Bool == true
        whole = o["whole"] as? [String: Any]; seen = o["seen"] as? [String: Any]; report = o["report"].flatMap { $0 is NSNull ? nil : $0 }
        self.isPart = isPart
        if let g = o["grades"], !(g is NSNull) { grades = try JSONDecoder().decode([String: ReadGrade].self, from: JSONSerialization.data(withJSONObject: g)) }
    }

    /// Files the work and the calendar. What is here already stays, whatever the reading lacks.
    @CoreActor public func file(into store: Store, readsGrades: Bool, isGoingOn: Bool = false, now: Date, calendar: Calendar) throws {
        if var w = work {
            w.account = account
            guard !w.assignments.isEmpty || (isPart || w.complete != true) && w.courses?.isEmpty == false else { throw SchoolProblem.failed("Schoology answered, but no schoolwork was found. What was read before is still here.") }
            if !readsGrades { for i in w.assignments.indices { w.assignments[i].grade = nil } }     // no new scores; what was kept stays as it is
            try store.mutate { d in
                let runs = d.syncRuns; ExtensionImport.apply(w, to: &d, now: now, calendar: calendar)
                if isGoingOn { d.syncRuns = runs }              // one reading, one line in the record
            }
        }
        if let feed { try store.mutate { d in FeedImporter.apply(feed, to: &d, now: now, calendar: calendar) } }
    }

    /// Adds the grades of a reading to what was recorded before. A course that is not in it keeps what it had.
    public static func record(_ read: [String: ReadGrade], account: SyncAccount, in home: URL, now: Date) throws {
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
    /// What was read before and when, for the reader to leave alone while it is fresh.
    public static func known(_ d: AppData) -> [String: [String: Any]] {
        let iso = ISO8601DateFormatter(); var out: [String: [String: Any]] = [:]
        for a in d.assignments { if let id = a.schoologyID, let at = a.school?.checkedAt { out[id] = ["schoologyId": id, "checkedAt": at.timeIntervalSince1970 * 1000, "due": a.dueDate.map(iso.string) ?? ""] } }
        return out
    }
}

/// Why nothing could be read, in the terms the screens use.
public enum SchoolProblem: Error, Equatable {
    case signedOut, offline, otherAccount, failed(String)
    public var title: String {
        switch self { case .signedOut: "Signed out of Schoology"; case .offline: "You’re offline"; case .otherAccount: "Signed in as someone else"; case .failed: "Schoology could not be read" }
    }
    public var text: String {
        switch self {
        case .signedOut: "What was read before is still here. Sign in again to update it."
        case .offline: "Showing what was read before. Your changes are saved on this \(Self.device)."
        case .otherAccount: "Nothing was changed. Sign in with the account this data belongs to, or add the other one in Settings."
        case .failed(let why): why
        }
    }
    nonisolated(unsafe) public static var device = "phone"
    public init(_ e: Error) {
        if let p = e as? SchoolProblem { self = p; return }
        let n = e as NSError
        let offline = [NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost, NSURLErrorTimedOut, NSURLErrorDataNotAllowed, NSURLErrorInternationalRoamingOff]
        self = n.domain == NSURLErrorDomain && offline.contains(n.code) ? .offline : .failed("What was read before is still here. " + (e is StoreError ? e.localizedDescription : ""))
    }
}
