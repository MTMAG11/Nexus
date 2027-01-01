import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

// Schoolwork in the student's own calendar: what goes there, and what has to change to make it so. docs/calendar.md, "From Nexus to your calendar".
// Nexus touches an event only when it carries Nexus's own mark. Everything else in that calendar is the student's and is not even looked at twice.

/// What the student chose. One for Apple's calendar and one for Google's, on each device by itself.
public struct CalendarExportSettings: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case work, tests, tasks, events, projects, classes
        public var label: String { switch self { case .work: "Assignments"; case .tests: "Tests and quizzes"; case .tasks: "My tasks"; case .events: "My events"; case .projects: "Project dates"; case .classes: "My classes" } }
    }
    public var kinds: Set<Kind> = [.work, .tests, .tasks]
    /// Courses whose things stay out.
    public var without: Set<UUID> = []
    /// Deadlines stand at the top of the day and not at their time.
    public var allDay = false
    public init() {}
}

/// One thing as it should stand in the calendar.
public struct CalendarEntry: Equatable, Sendable {
    public var key: String, title: String, start: Date, end: Date
    /// The dates of something without a time.
    public var day: LocalDate?, lastDay: LocalDate?
    public var place = "", notes = "", url: String?
    /// A deadline takes no time away.
    public var isFree = false
    public var print: String { ExportMark.short([title, day.map { "\($0)" } ?? "\(Int(start.timeIntervalSince1970))", lastDay.map { "\($0)" } ?? "\(Int(end.timeIntervalSince1970))", place, notes, url ?? "", isFree ? "1" : "0"].joined(separator: "\u{1f}"), 8) }
}

/// How Nexus knows its own events again, on this device and on another one.
public struct ExportMark: Equatable, Sendable {
    public var space: String, key: String, writer: String, turn: Int, print: String
    public init(space: String, key: String, writer: String, turn: Int, print: String) { self.space = space; self.key = key; self.writer = writer; self.turn = turn; self.print = print }
    static func short(_ t: String, _ n: Int) -> String { String(SHA256.hash(data: Data(t.utf8)).map { String(format: "%02x", $0) }.joined().prefix(n)) }
    /// A Schoology account, as the mark says it: nothing can be read out of it.
    public static func space(_ account: SyncAccount?) -> String { account.map { short("nexus-calendar|" + $0.scope, 8) } ?? "here" }
    static func key(_ k: String) -> String { short(k, 16) }
    public static let words = "Added by Nexus"
    public var text: String { "\(space).\(key).\(writer).\(turn).\(print)" }
    public init?(_ t: String) {
        let p = t.split(separator: ".", omittingEmptySubsequences: false).map(String.init); guard p.count == 5, let n = Int(p[3]), n > 0, p.allSatisfy({ !$0.isEmpty && $0.count <= 20 && $0.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) } }) else { return nil }
        self.init(space: p[0], key: p[1], writer: p[2], turn: n, print: p[4])
    }
    /// At the foot of an event's notes, for calendars that have no hidden place. What the student wrote after it is theirs.
    public static func foot(_ notes: String, _ m: ExportMark, tail: String = "") -> String { (notes.isEmpty ? "" : notes + "\n\n") + "\(words) [\(m.text)]" + tail }
    public static func read(_ notes: String?) -> (mark: ExportMark, tail: String)? {
        guard let n = notes, let r = n.range(of: #"Added by Nexus \[([a-z0-9.]+)\]"#, options: [.regularExpression, .backwards]), let m = ExportMark(String(n[r].dropFirst(words.count + 2).dropLast())) else { return nil }
        return (m, String(n[r.upperBound...]))
    }
    /// An event that Nexus put into a calendar is not shown in Nexus a second time.
    public static func isOurs(uid: String?, notes: String?) -> Bool { uid?.hasPrefix(head) == true || read(notes) != nil }
    /// The start of every event's number at Google, which only takes letters up to v.
    static let head = "nekus"
    static func id(_ space: String, _ key: String) -> String { head + short(space + "|" + key, 32) }
}

public enum CalendarExport {
    static let back = 14, ahead = 200, soon = 42
    /// Everything that belongs into the calendar now. Repeats and classes are written out for the next six weeks, deadlines as far as they are known.
    public static func entries(_ data: AppData, _ s: CalendarExportSettings, now: Date, calendar: Calendar) -> [CalendarEntry] {
        let today = LocalDate(now, zone: calendar.timeZone), from = today.adding(days: -back).instant(minute: 0, in: calendar.timeZone), to = today.adding(days: ahead).instant(minute: 0, in: calendar.timeZone), near = today.adding(days: soon).instant(minute: 0, in: calendar.timeZone)
        var bare = data; if !s.kinds.contains(.classes) { bare.timetables = [] }; if !s.kinds.contains(.events) { bare.events = []; bare.workSessions = [] }
        let work = Dictionary(data.assignments.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }), tasks = Dictionary(data.tasks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }), events = Dictionary(data.events.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }), courses = Dictionary(data.courses.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var out: [CalendarEntry] = [], seen = Set<String>()
        func web(_ u: String?) -> String? { u.flatMap { $0.hasPrefix("https://") ? $0 : nil } }
        for i in Agenda.items(bare, from: from, to: to, calendar: calendar) {
            if let c = i.courseID, s.without.contains(c) { continue }; let course = i.courseID.flatMap { courses[$0] }.map { $0.nickname.flatMap { $0.isEmpty ? nil : $0 } ?? $0.name }
            var key: String, place = "", notes = "", url: String?, title = i.title, due = true
            switch i.kind {
            case .assignment(let id): guard s.kinds.contains(i.isAssessment ? .tests : .work), let a = work[id] else { continue }; key = "a:" + (a.schoologyID ?? id.uuidString); url = web(a.url); notes = course ?? a.courseName
            case .task(let id): guard s.kinds.contains(.tasks), let t = tasks[id] else { continue }; key = "t:" + id.uuidString; notes = [course ?? "", t.notes].filter { !$0.isEmpty }.joined(separator: "\n\n"); due = !i.isTimedTask
            case .projectDeadline(let id): guard s.kinds.contains(.projects) else { continue }; key = "p:" + id.uuidString
            case .milestone(let p, let m): guard s.kinds.contains(.projects) else { continue }; key = "p:\(p.uuidString):\(m.uuidString)"; notes = i.subtitle
            case .event(let id): guard i.start < near, let e = events[id] else { continue }; key = "e:\(id.uuidString)" + (i.occurrence.map { "@\($0.day)" } ?? ""); place = e.location; notes = e.notes; url = web(e.url); due = false
            case .workSession(let id): guard i.start < near else { continue }; key = "w:" + id.uuidString; notes = "Work session"; due = false
            case .classBlock(let id): guard i.start < near else { continue }; key = "c:" + id; notes = i.subtitle; due = false
            case .appleEvent: continue
            }
            guard seen.insert(key).inserted else { continue }; if i.completed { title = "✓ " + title }
            var e = CalendarEntry(key: ExportMark.key(key), title: String(title.prefix(300)), start: i.start, end: max(i.start, i.end), place: String(place.prefix(300)), notes: String(notes.prefix(2000)), url: url, isFree: due)
            if i.allDay || due && s.allDay { let d = LocalDate(i.start, zone: calendar.timeZone); e.day = d; e.lastDay = due ? d : max(d, LocalDate(max(i.start, i.end.addingTimeInterval(-1)), zone: calendar.timeZone)) }
            out.append(e)
        }
        return out.sorted { abs($0.start.timeIntervalSince(now)) < abs($1.start.timeIntervalSince(now)) }
    }
    static func span(now: Date, zone: TimeZone) -> (from: Date, to: Date) { let t = LocalDate(now, zone: zone); return (t.adding(days: -back - 1).instant(minute: 0, in: zone), t.adding(days: ahead + 400).instant(minute: 0, in: zone)) }

    // MARK: What has to change. The same in the extension (src/core/calexport.js); Contracts/calendar-export-vectors.json

    public struct Found: Equatable, Sendable { public var id: String, mark: ExportMark, isPast: Bool, tail = ""; public init(id: String, mark: ExportMark, isPast: Bool, tail: String = "") { self.id = id; self.mark = mark; self.isPast = isPast; self.tail = tail } }
    /// What this device knows of its own doing.
    public struct Book: Codable, Equatable, Sendable {
        public var writer: String, turn = 1, space = "here"
        /// What was written, by key, and what the student took out of the calendar by hand, which stays out.
        public var written: [String: String] = [:], out: Set<String> = [], heldAt: Double?
        public init(writer: String) { self.writer = writer }
    }
    public enum Standing: String, Sendable { case fine, other, emptied, held }
    public struct Plan: Equatable, Sendable { public var standing = Standing.fine, add: [String] = [], change: [String: String] = [:], remove: [String] = [], book: Book; init(standing: Standing = .fine, book: Book) { self.standing = standing; self.book = book } }
    /// `want` and `found` are of this Schoology account only. `sure`: the student just changed what goes there, so that much may go at once.
    public static func plan(_ want: [(key: String, print: String)], _ found: [Found], _ book: Book, now: Double, sure: Bool = false) -> Plan {
        var b = book; let wanted = Dictionary(want.map { ($0.key, $0.print) }, uniquingKeysWith: { a, _ in a })
        // One device writes. The later turn counts; of two that began at once, the one whose number is higher.
        if found.contains(where: { $0.mark.turn > b.turn || $0.mark.turn == b.turn && $0.mark.writer > b.writer }) { return Plan(standing: .other, book: b) }
        // New here, and somebody else's work is in it already: asked first, never taken over by chance.
        if b.written.isEmpty, b.out.isEmpty, found.contains(where: { $0.mark.turn == b.turn }), !found.contains(where: { $0.mark.writer == b.writer }) { return Plan(standing: .other, book: b) }
        if found.isEmpty, b.written.keys.filter({ wanted[$0] != nil && !b.out.contains($0) }).count >= 3 { return Plan(standing: .emptied, book: b) }
        var p = Plan(book: b), mine: [String: Found] = [:]
        for f in found.sorted(by: { $0.id < $1.id }) {
            if let first = mine[f.mark.key] { if f.mark.writer != b.writer { p.remove.append(f.id) } else if first.mark.writer != b.writer { p.remove.append(first.id); mine[f.mark.key] = f } } else { mine[f.mark.key] = f }
        }
        for (key, print) in want where wanted[key] == print {
            if let f = mine[key] { b.out.remove(key); b.written[key] = print; if f.mark.print != print || f.mark.writer != b.writer || f.mark.turn != b.turn { p.change[f.id] = key } }
            else if b.written[key] != nil { b.out.insert(key) } else if !b.out.contains(key) { p.add.append(key) }
        }
        // What is over stays where it is, as in any calendar.
        let gone = mine.values.filter { wanted[$0.mark.key] == nil && !$0.isPast }.map(\.id).sorted()
        // Half of it at once is more likely a reading that failed than a teacher: that waits six hours for a second opinion.
        if !sure, gone.count > 5, gone.count * 2 >= mine.count, now - (b.heldAt ?? now) < 21_600 { b.heldAt = b.heldAt ?? now; p.standing = .held } else { b.heldAt = nil; p.remove += gone }
        p.remove.sort(); b.written = b.written.filter { wanted[$0.key] != nil }; b.out = b.out.filter { wanted[$0] != nil }; p.book = b; return p
    }
}
