import Foundation

/// What a widget needs for the next days, worked out by the app and left where the widget may read it. A widget never opens the database, and a
/// day it was not told about is not guessed. Breaks, short days and cancelled classes are in it already, because the timetable is.
public struct Glance: Codable, Equatable, Sendable {
    public struct Stop: Codable, Equatable, Sendable, Identifiable { public var id: String, title: String, room: String, colorHex: String, start: Date, end: Date, isClass: Bool, course: UUID?
        public init(id: String, title: String, room: String, colorHex: String, start: Date, end: Date, isClass: Bool, course: UUID?) { (self.id, self.title, self.room, self.colorHex, self.start, self.end, self.isClass, self.course) = (id, title, room, colorHex, start, end, isClass, course) }
    }
    public struct Due: Codable, Equatable, Sendable, Identifiable {
        /// "assignment/…" or "task/…", as in a link into the app.
        public var id: String
        public var title: String, course: String, colorHex: String
        public var due: Date?, day: LocalDate?, hasTime: Bool, isTest: Bool, isStarred: Bool, isMissing: Bool
        /// From when it is late.
        public var late: Date?
        /// When that has come, nothing says whether it was handed in: it is then neither late nor due, as in every list ("Check status").
        public var unsure: Bool?
        public init(id: String, title: String, course: String, colorHex: String, due: Date?, day: LocalDate?, hasTime: Bool, isTest: Bool, isStarred: Bool, isMissing: Bool, late: Date?, unsure: Bool? = nil) {
            (self.id, self.title, self.course, self.colorHex, self.due, self.day) = (id, title, course, colorHex, due, day); (self.hasTime, self.isTest, self.isStarred, self.isMissing, self.late, self.unsure) = (hasTime, isTest, isStarred, isMissing, late, unsure)
        }
    }
    /// The theme, as far as a widget wears it.
    public struct Look: Codable, Equatable, Sendable {
        public var dark: Bool, ground: String, panel: String, ink: String, quiet: String, accent: String, danger: String, font: String, art: String?, artOpacity: Double
        /// Nil: the student's phone or Mac decides between light and dark.
        public var follows: Bool
        public init(dark: Bool, ground: String, panel: String, ink: String, quiet: String, accent: String, danger: String, font: String, art: String?, artOpacity: Double, follows: Bool) {
            (self.dark, self.ground, self.panel, self.ink, self.quiet, self.accent, self.danger, self.font, self.art, self.artOpacity, self.follows) = (dark, ground, panel, ink, quiet, accent, danger, font, art, artOpacity, follows)
        }
        public init(_ t: ThemeSpec, follows: Bool) {
            let bg = t.color("bg"), top = t.color("surface"), b = t.background
            func read(_ k: String, _ r: Double) -> String { ThemeInk.readable(t.color(k), on: [bg, top], ratio: r) }
            self.init(dark: t.base == .dark, ground: bg, panel: top, ink: read("text", 7), quiet: read("textMuted", 4.5), accent: read("accent", 4.5), danger: read("danger", 4.5), font: t.font,
                      art: b.enabled && b.kind == "library" && ArtLibrary.find(b.media) != nil ? b.media : nil, artOpacity: b.opacity, follows: follows)
        }
    }
    public var v = 1
    public var zone: String
    public var stops: [Stop] = []
    public var due: [Due] = []
    /// Days without school that have a name, or that a break covers.
    public var closed: [String: String] = [:]
    public var hasTimetable = false
    public var look: Look?
    /// The last day this says anything about.
    public var until: Date

    public init(zone: String, until: Date) { self.zone = zone; self.until = until }

    public static let days = 10
    public static func make(_ d: AppData, now: Date, calendar: Calendar, look: Look? = nil) -> Glance {
        let zone = EventClock.zone(d), today = LocalDate(now, zone: zone), from = today.instant(minute: 0, in: zone), to = today.adding(days: days).instant(minute: 0, in: zone)
        var g = Glance(zone: zone.identifier, until: to); g.look = look
        func name(_ id: UUID?) -> Course? { id.flatMap { i in d.courses.first { $0.id == i } } }
        for n in 0..<days {
            let day = TimetableEngine.day(today.adding(days: n), in: d.timetables, zone: zone)
            if day.state != .none { g.hasTimetable = true }
            if day.state == .closed { g.closed["\(day.date)"] = day.exceptionName ?? "" }
            g.stops += day.blocks.filter { $0.block.kind != .passing }.map { b in
                let c = name(b.schoolClass?.courseID)
                return Stop(id: b.id, title: c?.nickname ?? b.title, room: b.room, colorHex: b.colorHex, start: b.start, end: b.end, isClass: b.isClass, course: b.schoolClass?.courseID) }
        }
        // Over a long break the first class after it is still worth a word.
        if g.hasTimetable, !g.stops.contains(where: { $0.start > now }), let b = DaySnapshot.make(d, now: now, calendar: calendar).next {
            g.stops.append(Stop(id: b.id, title: name(b.schoolClass?.courseID)?.nickname ?? b.title, room: b.room, colorHex: b.colorHex, start: b.start, end: b.end, isClass: b.isClass, course: b.schoolClass?.courseID)) }
        g.stops += Agenda.items(d, from: from, to: to, calendar: calendar).compactMap { i in
            guard case .event = i.kind, !i.allDay else { return nil }
            return Stop(id: i.id, title: i.title, room: i.subtitle, colorHex: i.colorHex, start: i.start, end: i.end, isClass: false, course: nil) }
        g.stops.sort { ($0.start, $0.id) < ($1.start, $1.id) }
        let open = WorkList.items(d, now: now, calendar: calendar).filter { e in !e.isDone && !e.isSettled && (e.isStarred || e.isMissing || e.isOverdue || e.day.map { $0 < today.adding(days: days) } == true) }
        let unsure = Set(d.assignments.lazy.filter(\.isUnverifiedPast).map { WorkEntry.Ref.assignment($0.id) })
        g.due = open.sorted { ($0.day ?? .distant, $0.due ?? .distantFuture, $0.title) < ($1.day ?? .distant, $1.due ?? .distantFuture, $1.title) }.prefix(80).map { e in
            let c = name(e.courseID), id: String; switch e.id { case .assignment(let a): id = "assignment/\(a)"; case .task(let t): id = "task/\(t)" }
            return Due(id: id, title: e.title, course: c.map { $0.nickname ?? $0.name } ?? "", colorHex: c?.colorHex ?? "", due: e.due, day: e.day, hasTime: e.hasTime, isTest: e.isAssessment, isStarred: e.isStarred, isMissing: e.isMissing,
                       late: e.hasTime ? e.due : e.day.map { $0.adding(days: 1).instant(minute: 0, in: zone) }, unsure: unsure.contains(e.id) ? true : nil) }
        return g
    }

    // MARK: At a moment

    public var clock: TimeZone { TimeZone(identifier: zone) ?? .current }
    public struct Moment: Equatable, Sendable {
        public var today: LocalDate, current: Stop? = nil, next: Stop? = nil, nextIsToday = false
        /// The rest of today, or the next day that has anything when today's is over.
        public var ahead: [Stop] = [], aheadDay: LocalDate
        /// Nil: an ordinary day. Empty: no school, without a name.
        public var closed: String?
        public var late: [Due] = [], due: [Due] = [], dueToday = 0
        public var isKnown = true
    }
    public func moment(_ now: Date) -> Moment {
        let z = clock, today = LocalDate(now, zone: z); var m = Moment(today: today, aheadDay: today)
        m.isKnown = now < until; m.closed = closed["\(today)"]
        m.current = stops.last { $0.start <= now && now < $0.end && $0.isClass } ?? stops.last { $0.start <= now && now < $0.end }
        m.next = stops.first { $0.start > now }; m.nextIsToday = m.next.map { LocalDate($0.start, zone: z) == today } ?? false
        m.ahead = stops.filter { $0.end > now && LocalDate($0.start, zone: z) == today }
        if m.ahead.isEmpty, let n = m.next { m.aheadDay = LocalDate(n.start, zone: z); m.ahead = stops.filter { LocalDate($0.start, zone: z) == m.aheadDay } }
        let past = due.filter { $0.isMissing || $0.late.map { $0 <= now } == true }
        m.late = past.filter { $0.isMissing || $0.unsure != true }
        m.due = due.filter { d in !past.contains { $0.id == d.id } || d.isStarred && !m.late.contains { $0.id == d.id } }; m.dueToday = m.due.filter { $0.day == today }.count
        return m
    }
    /// How much is due on each of the next seven days.
    public func week(_ now: Date) -> [(day: LocalDate, due: [Due])] { let t = LocalDate(now, zone: clock); return (0..<7).map { n in let d = t.adding(days: n); return (d, due.filter { $0.day == d }) } }
    /// When what is shown changes: a class begins or ends, something becomes late, a day turns. Nothing in between, so a widget sleeps.
    public func changes(after now: Date, within: TimeInterval = 36 * 3600, limit: Int = 60) -> [Date] {
        let last = min(until, now.addingTimeInterval(within)), t = LocalDate(now, zone: clock)
        let all = stops.flatMap { [$0.start, $0.end] } + due.compactMap(\.late) + (1...3).map { t.adding(days: $0).instant(minute: 0, in: clock) }
        return Array(Set(all.filter { $0 > now && $0 <= last })).sorted().prefix(limit).map { $0 }
    }

    // MARK: Ticks left by a Mac's widget

    // On a Mac a widget runs by itself, outside the app and unable to open its data. It leaves a note; the app reads it when it next looks.
    private static func notes(_ folder: URL) -> [URL] { ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "tick" }.sorted { $0.path < $1.path } }
    private static func reference(_ s: String) -> String? {
        let p = s.split(separator: "/", omittingEmptySubsequences: false); guard p.count == 2, p[0] == "assignment" || p[0] == "task", let id = UUID(uuidString: String(p[1])) else { return nil }; return "\(p[0])/\(id)" }
    public static func leaveTick(_ work: String, _ folder: URL) throws {
        guard let r = reference(work) else { return }
        try Data(r.utf8).write(to: folder.appendingPathComponent(r.replacingOccurrences(of: "/", with: "-") + ".tick"), options: .atomic)
    }
    public static func ticks(_ folder: URL) -> Set<String> { Set(notes(folder).prefix(200).compactMap { u in (try? Data(contentsOf: u)).flatMap { $0.count < 80 ? String(data: $0, encoding: .utf8) : nil }.flatMap(reference) }) }
    /// What was ticked, once.
    public static func takeTicks(_ folder: URL) -> Set<String> { let t = ticks(folder); notes(folder).forEach { try? FileManager.default.removeItem(at: $0) }; return t }
    public func without(_ ticked: Set<String>) -> Glance { guard !ticked.isEmpty else { return self }; var g = self; g.due.removeAll { ticked.contains($0.id) }; return g }

    // MARK: Where it lies

    /// `part`: two apps of one family on a phone share a group, and each has its own place in it.
    public static func folder(group: String?, part: String? = nil) -> URL? { group.flatMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }?.appendingPathComponent("Glance" + (part ?? ""), isDirectory: true) }
    public static func read(_ folder: URL) -> Glance? { (try? Data(contentsOf: folder.appendingPathComponent("glance.json"))).flatMap { try? JSONDecoder().decode(Glance.self, from: $0) } }
    /// True when it says something new: only then are widgets asked to draw again.
    @discardableResult public func write(_ folder: URL) -> Bool {
        let e = JSONEncoder(); e.outputFormatting = .sortedKeys; let f = folder.appendingPathComponent("glance.json")
        guard let b = try? e.encode(self), (try? Data(contentsOf: f)) != b else { return false }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do { try b.write(to: f, options: .atomic) } catch { return false }
        FilePermissions.restrict(f); return true
    }
    @discardableResult public static func clear(_ folder: URL) -> Bool { (try? FileManager.default.removeItem(at: folder)) != nil }
}
private extension LocalDate { static let distant = LocalDate(year: 9999, month: 1, day: 1) }
