import Foundation

/// A school's own days, bells and dates, passed on to others: the format `nexus-school-days`. It has room for what a school publishes and for nothing about a
/// student: no classes, rooms, teachers or notes. The same rules as the extension's src/core/schoolplan.js, which the service uses too;
/// `Contracts/school-plan-vectors.json` holds both to them.
public struct SchoolPlan: Equatable, Sendable {
    public struct School: Equatable, Sendable { public var name = "", part = "", city = "", region = "", country = "", source = ""; public init() {} }
    public struct Block: Equatable, Sendable { public var label: String, kind: String, start: Int, end: Int }
    public struct Day: Equatable, Sendable { public var name: String, blocks: [Block] }
    public struct Break: Equatable, Sendable { public var name: String, start: LocalDate, end: LocalDate }
    public var school = School(), start: LocalDate, end: LocalDate, weekly = false, weekdays: [Int] = [2, 3, 4, 5, 6], days: [Day] = [], anchors: [LocalDate] = [], closed: [Break] = []

    public var title: String { school.name + (school.part.isEmpty ? "" : ", " + school.part) }
    public var year: String { let a = String(start.description.prefix(4)), b = String(end.description.prefix(4)); return a == b ? a : a + "-" + b.suffix(2) }
    public var periods: [String] { var seen = Set<String>(); return days.flatMap(\.blocks).filter { $0.kind == "classPeriod" }.map(\.label).filter { seen.insert($0).inserted } }

    // MARK: Reading, with the first thing that is wrong in plain words

    static func words(_ v: JSONValue?, _ n: Int) -> String {
        let hidden = Set("\u{200e}\u{200f}\u{202a}\u{202b}\u{202c}\u{202d}\u{202e}\u{2066}\u{2067}\u{2068}\u{2069}<>\u{7f}".unicodeScalars)
        let t = String(String.UnicodeScalarView((v?.text ?? "").unicodeScalars.map { $0.value < 32 || hidden.contains($0) ? " " : $0 })).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return String(decoding: Array(t.utf16.prefix(n)), as: UTF16.self).trimmingCharacters(in: .whitespaces)
    }
    private static func date(_ v: JSONValue?) -> LocalDate? { v?.text.flatMap { $0.count == 10 ? LocalDate($0) : nil } }
    static func read(_ v: JSONValue?) throws -> SchoolPlan {
        func need(_ ok: Bool, _ t: String) throws { if !ok { throw StoreError(t) } }
        try need(v?["format"]?.text == "nexus-school-days", "This is not a school schedule from Nexus."); try need(v?["version"]?.amount == 1, "This schedule was made with a newer Nexus. Update Nexus to use it.")
        guard let a = date(v?["start"]), let b = date(v?["end"]), b > a, a.adding(days: 400) >= b else { throw StoreError("The school year needs a first and a last day.") }
        var p = SchoolPlan(start: a, end: b); let s = v?["school"]
        p.school.name = words(s?["name"], 80); p.school.part = words(s?["part"], 40); p.school.city = words(s?["city"], 60); p.school.region = words(s?["region"], 40); p.school.country = words(s?["country"], 40); p.school.source = words(s?["source"], 200)
        try need(p.school.name.count >= 3, "Which school is it?"); try need(!p.school.city.isEmpty && !p.school.region.isEmpty, "Add the city and the state, so that others find the right school.")
        try need(p.school.source.isEmpty || p.school.source.hasPrefix("https://") && !p.school.source.contains(" "), "The page with the bell schedule must begin with https://.")
        p.weekly = v?["pattern"]?.text == "weekly"; if case .array(let w)? = v?["weekdays"] { p.weekdays = Array(Set(w.compactMap { $0.amount.flatMap(Int.init(exactly:)) }.filter { (1...7).contains($0) })).sorted() }; try need(!p.weekdays.isEmpty, "Choose the days with school.")
        p.days = (v?["days"]?.list ?? []).prefix(20).map { d in Day(name: words(d.list.first, 30), blocks: (d.list.count > 1 ? d.list[1].list : []).prefix(24).map { b in let l = b.list
            return Block(label: words(l.first, 30), kind: l.count > 1 ? BlockKind(rawValue: l[1].text ?? "")?.rawValue ?? "other" : "other", start: l.count > 2 ? l[2].amount.flatMap(Int.init(exactly:)) ?? -1 : -1, end: l.count > 3 ? l[3].amount.flatMap(Int.init(exactly:)) ?? -1 : -1) }.sorted { ($0.start, $0.end) < ($1.start, $1.end) }) }
        try need(!p.days.isEmpty, "The schedule has no days yet.")
        for d in p.days {
            try need(!d.name.isEmpty, "Every day needs a name."); try need(!d.blocks.isEmpty || p.days.count > 1, "The schedule has no times yet.")
            try need(d.blocks.allSatisfy { !$0.label.isEmpty && $0.start >= 0 && $0.end <= 1440 && $0.end > $0.start }, "\(d.name) has a time that ends before it begins."); for (x, y) in zip(d.blocks, d.blocks.dropFirst()) { try need(y.start >= x.end, "\(d.name): \(x.label) and \(y.label) are at the same time.") }
        }
        if p.weekly { try need(p.days.count == p.weekdays.count, "A weekly schedule needs one day for each school day of the week.") }
        p.anchors = Array(Set((v?["anchors"]?.list ?? []).compactMap(date).filter { $0 >= a && $0 <= b }).sorted().prefix(12)); if p.anchors.isEmpty { p.anchors = [a] }
        p.closed = (v?["closed"]?.list ?? []).prefix(60).compactMap { c in let l = c.list; guard l.count > 1, let x = date(l[1]) else { return nil }; let y = l.count > 2 ? date(l[2]) ?? x : x, n = words(l[0], 40); return y >= x && y >= a && x <= b ? Break(name: n.isEmpty ? "No school" : n, start: x, end: y) : nil }.sorted { $0.start < $1.start }
        return p
    }
    public var json: JSONValue {
        func s(_ t: String) -> JSONValue { .string(t) }; func n(_ i: Int) -> JSONValue { .number(Double(i)) }
        return .object(["format": s("nexus-school-days"), "version": n(1), "school": .object(["name": s(school.name), "part": s(school.part), "city": s(school.city), "region": s(school.region), "country": s(school.country), "source": s(school.source)]),
            "start": s(start.description), "end": s(end.description), "pattern": s(weekly ? "weekly" : "rotation"), "weekdays": .array(weekdays.map(n)), "days": .array(days.map { .array([s($0.name), .array($0.blocks.map { .array([s($0.label), s($0.kind), n($0.start), n($0.end)]) })]) }),
            "anchors": .array(anchors.map { s($0.description) }), "closed": .array(closed.map { .array([s($0.name), s($0.start.description), s($0.end.description)]) })])
    }

    // MARK: In and out of a student's schedule

    /// `base`: a schedule to change; its name, classes, rooms and days off stay, and each period keeps its class. Dates of a year that is over are left out.
    public func timetable(today: LocalDate, over base: Timetable? = nil) -> Timetable {
        let y = Int(today.description.prefix(4))! - (today.description.dropFirst(5) >= "07-01" ? 0 : 1)
        var t = base ?? Timetable(name: "School year", start: LocalDate("\(y)-09-01")!, end: LocalDate("\(y + 1)-06-15")!)
        let made = days.map { d in DayTemplate(name: d.name, blocks: d.blocks.map { b in
            var x = TimetableBlock(label: b.kind == "classPeriod" && b.label.count <= 2 ? "Period \(b.label)" : b.label, kind: BlockKind(rawValue: b.kind) ?? .other, startMinute: b.start, endMinute: b.end); if b.kind == "classPeriod" { x.period = b.label }; return x }) }
        t.periods = periods.map { l in t.period(l) ?? PeriodDef(label: l) }
        t.pattern = weekly ? .weekly : .rotation; t.cycleWeeks = 1; t.schoolWeekdays = weekdays; t.defaultClosure = .pause; t.templates = made
        t.weeklyTemplates = weekly ? Dictionary(uniqueKeysWithValues: zip(weekdays, made).map { ("0-\($0)", $1.id) }) : [:]; t.rotationDays = weekly ? [] : made.map { RotationDay(label: $0.name, templateID: $0.id) }
        let kept = t.exceptions.filter { $0.kind == .closed || $0.kind == .positionOverride && ($0.position ?? 0) < made.count }
        guard today <= end else { t.exceptions = kept; t.anchors = [RotationAnchor(date: t.start, position: 0)]; return t }
        t.start = start; t.end = end; t.anchors = anchors.map { RotationAnchor(date: $0, position: 0) }
        // The student's own days come last: the last one that covers a date counts.
        t.exceptions = closed.filter { c in !kept.contains { $0.kind == .closed && $0.start <= c.start && $0.end >= c.end } }.map { ScheduleException(start: $0.start, end: $0.end, name: $0.name, kind: .closed) } + kept
        return t
    }
    /// What a school publishes, out of a student's schedule. `closed`: the days off that are the school's; the others stay here. Nil for two different weeks.
    public init?(_ t: Timetable, school: School, closed ids: Set<UUID>) {
        if t.pattern == .weekly, t.cycleWeeks > 1 { return nil }; guard let last = t.end else { return nil }
        self.init(start: t.start, end: last); self.school = school; weekly = t.pattern == .weekly; weekdays = t.schoolWeekdays.sorted()
        func day(_ name: String, _ d: DayTemplate?) -> Day { Day(name: name, blocks: (d?.blocks ?? []).sorted { $0.startMinute < $1.startMinute }.map { Block(label: $0.kind == .classPeriod ? $0.period ?? $0.label : $0.label, kind: $0.kind.rawValue, start: $0.startMinute, end: $0.endMinute) }) }
        days = weekly ? weekdays.enumerated().map { i, w in let d = t.template(t.weeklyTemplates["0-\(w)"]); return day(d?.name ?? "Day \(i + 1)", d) } : t.rotationDays.map { day($0.label, t.template($0.templateID)) }
        anchors = weekly ? [] : t.anchors.filter { $0.position == 0 }.map(\.date); closed = t.exceptions.filter { $0.kind == .closed && ids.contains($0.id) }.map { Break(name: $0.name, start: $0.start, end: $0.end) }
    }
    /// The class times this schedule would change: those of the same school year. Nil when there are none, or when it is for another year; then it goes beside what is there, and nothing is replaced.
    public func target(in all: [Timetable], today: LocalDate) -> Timetable? {
        let same = all.filter { t in t.archivedAt == nil && t.parentID == nil && (today > end ? t.contains(today) : t.start <= end && (t.end ?? t.start.adding(days: 300)) >= start && abs(t.start.days(until: start)) < 200) }
        return same.first { $0.contains(today) } ?? same.max { ($0.start, $0.createdAt) < ($1.start, $1.createdAt) }
    }
    init(start: LocalDate, end: LocalDate) { self.start = start; self.end = end }
    /// Read back by the rules a published one has to pass, so what is wrong is said before anything is sent.
    public func checked() throws -> SchoolPlan { try Self.read(json) }
    /// A longer one is most likely the school's; which are is for the student to say.
    public static func looksShared(_ e: ScheduleException) -> Bool { e.kind == .closed && e.start.adding(days: 2) <= e.end }
}
