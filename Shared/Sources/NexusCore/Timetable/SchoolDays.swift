import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

// Days that are not like the others: breaks and holidays, short days, late starts, exam days, one class that does not happen. All of them are the
// timetable's own exceptions (`ScheduleException`), so countdowns, reminders, widgets and the extension follow them without knowing how they were made.
// Deadlines are never touched: work can be due in a break.

/// A stretch of such days as a person thinks of it: "Exams, 12 to 16 January", however many exceptions hold it.
public struct SpecialDays: Identifiable, Equatable, Sendable {
    public enum Kind: Equatable, Sendable { case closed, changed }
    public var kind: Kind, name: String, start: LocalDate, end: LocalDate
    /// The exceptions behind it, in however many timetables.
    public var exceptions: Set<UUID>
    public var id: String { "\(name)|\(start)|\(kind == .closed)" }
}

public enum SchoolDays {
    /// What a day that is held differently looks like.
    public enum Change: Equatable, Sendable {
        /// School is over at this minute, or begins at it. `squeezed`: every class is held, each shorter; otherwise what lies outside is dropped.
        case leaves(at: Int, squeezed: Bool), begins(at: Int, squeezed: Bool)
        /// The times of another day.
        case follows(UUID)
        /// The usual times, with a name: exams, a special week.
        case named
    }

    // MARK: Making them

    /// The timetables a stretch of days concerns, each at the outermost period that hands its days down, so one break reaches both semesters.
    static func holders(from: LocalDate, to: LocalDate, in all: [Timetable]) -> [UUID] {
        var out: [UUID] = []
        for n in from.dayNumber...max(from.dayNumber, min(to.dayNumber, from.dayNumber + 400)) {
            guard var t = TimetableEngine.active(on: LocalDate(dayNumber: n), in: all).flatMap({ a in all.first { $0.id == a.id } }) else { continue }
            while t.isInheriting, let p = all.first(where: { $0.id == t.parentID }), p.archivedAt == nil { t = p }
            if !out.contains(t.id) { out.append(t.id) }
        }
        return out
    }
    private static func edit(_ id: UUID, in d: inout AppData, _ body: (inout Timetable) -> Void) {
        guard let i = d.timetables.firstIndex(where: { $0.id == id }) else { return }
        let all = d.timetables; var t = all[i].resolved(in: all); body(&t); t.modifiedAt = Date(); d.timetables[i] = Timetable.storing(t, in: all)
    }

    /// No school on these days. Where no timetable covers any of them (summer, or none has been made) they become an all-day event, so they can still
    /// be seen. The same `id` again replaces what it stood for.
    public static func close(_ name: String, from: LocalDate, to: LocalDate, id: UUID = UUID(), rotation: RotationEffect? = nil, in d: inout AppData, zone: TimeZone) {
        remove([id], in: &d)
        let end = max(from, to), ids = holders(from: from, to: end, in: d.timetables)
        guard !ids.isEmpty else {
            var e = EventItem(title: name, start: from.instant(minute: 0, in: zone), end: end.adding(days: 1).instant(minute: 0, in: zone), allDay: true); e.wall = EventWall(start: WallTime(from), end: WallTime(end)); e.id = id; e.category = .school
            if let i = d.events.firstIndex(where: { $0.id == id }) { e.createdAt = d.events[i].createdAt; d.events[i] = e } else { d.events.append(e) }
            return
        }
        for t in ids { edit(t, in: &d) { x in var e = ScheduleException(start: from, end: end, name: name, kind: .closed, rotation: rotation ?? x.defaultClosure); e.id = id; x.exceptions.append(e) } }
    }

    /// School is held, but not as usual. Days without school stay without.
    public static func change(_ name: String, from: LocalDate, to: LocalDate, _ change: Change, in d: inout AppData, zone: TimeZone) {
        let all = d.timetables, days = (from.dayNumber...max(from.dayNumber, min(to.dayNumber, from.dayNumber + 60))).map(LocalDate.init(dayNumber:))
        struct Run { var holder: UUID; var shape: UUID; var start: LocalDate; var end: LocalDate }
        var runs: [Run] = []
        for day in days {
            guard let t = TimetableEngine.active(on: day, in: all) else { continue }
            let r = t.resolve(day, zone: zone); guard r.state == .school, let shape = r.templateID, let holder = holders(from: day, to: day, in: all).first else { continue }
            if let l = runs.last, l.holder == holder, l.shape == shape, l.end.adding(days: 1) == day { runs[runs.count - 1].end = day } else { runs.append(Run(holder: holder, shape: shape, start: day, end: day)) }
        }
        var made: [String: UUID] = [:]                                // one new day for each kind of day there is
        for r in runs {
            // The day may belong to an inner period; its shape is copied to where the exception is kept.
            guard let source = TimetableEngine.active(on: r.start, in: all)?.template(r.shape) else { continue }
            edit(r.holder, in: &d) { t in
                var template: UUID
                switch change {
                case .follows(let other): template = other
                default:
                    let key = "\(r.holder)|\(r.shape)"
                    if let known = made[key] { template = known } else {
                        var c = source.copy(named: name); c.special = true
                        if case .leaves(let m, let squeezed) = change { c.blocks = shorten(c.blocks, endingAt: m, squeezed: squeezed) }
                        if case .begins(let m, let squeezed) = change { c.blocks = shorten(c.blocks, startingAt: m, squeezed: squeezed) }
                        if t.template(c.id) == nil { t.templates.append(c) }
                        made[key] = c.id; template = c.id
                    }
                }
                if t.template(template) == nil, let s = TimetableEngine.active(on: r.start, in: all)?.template(template) { t.templates.append(s) }
                t.exceptions.append(ScheduleException(start: r.start, end: r.end, name: name, kind: .special, rotation: t.pattern == .rotation ? .keep : .pause, templateID: template))
            }
        }
    }

    /// Classes that do not happen on one day. The others keep their times.
    public static func cancel(_ blocks: Set<UUID>, on day: LocalDate, name: String = "Changed day", in d: inout AppData, zone: TimeZone) {
        guard let t = TimetableEngine.active(on: day, in: d.timetables), t.resolve(day, zone: zone).state == .school else { return }
        let was = t.exception(on: day); var (x, id) = t.customizing(day, name: was?.kind == .special ? was!.name : name, zone: zone)
        guard let i = x.templates.firstIndex(where: { $0.id == id }), let shape = t.template(t.resolve(day, zone: zone).templateID) else { return }
        // The copy has entries of its own, in the same order.
        x.templates[i].blocks = zip(shape.blocks, x.templates[i].blocks).filter { !blocks.contains($0.0.id) }.map(\.1)
        x.modifiedAt = Date()
        if let j = d.timetables.firstIndex(where: { $0.id == t.id }) { d.timetables[j] = Timetable.storing(x, in: d.timetables) }
    }

    /// Takes them back: the usual schedule returns, and a day's shape nobody uses any more goes with them.
    public static func remove(_ ids: Set<UUID>, in d: inout AppData) {
        guard !ids.isEmpty else { return }
        for i in d.timetables.indices where d.timetables[i].exceptions.contains(where: { ids.contains($0.id) }) {
            let shapes = Set(d.timetables[i].exceptions.filter { ids.contains($0.id) }.compactMap(\.templateID))
            d.timetables[i].exceptions.removeAll { ids.contains($0.id) }; d.timetables[i].modifiedAt = Date()
            let used = Set(d.timetables.flatMap { $0.exceptions.compactMap(\.templateID) + $0.rotationDays.compactMap(\.templateID) + Array($0.weeklyTemplates.values) })
            d.timetables[i].templates.removeAll { $0.special == true && shapes.contains($0.id) && !used.contains($0.id) }
        }
        for i in d.events.indices where ids.contains(d.events[i].id) && d.events[i].category == .school { d.events[i].deletedAt = Date() }
    }

    // MARK: Short days

    static func shorten(_ blocks: [TimetableBlock], endingAt m: Int, squeezed: Bool) -> [TimetableBlock] {
        guard let first = blocks.map(\.startMinute).min(), let last = blocks.map(\.endMinute).max(), m > first, m < last else { return blocks }
        return squeezed ? fit(blocks, from: first, to: m) : blocks.compactMap { b in var b = b; guard b.startMinute < m else { return nil }; b.endMinute = min(b.endMinute, m); return b.minutes >= 5 ? b : nil }
    }
    static func shorten(_ blocks: [TimetableBlock], startingAt m: Int, squeezed: Bool) -> [TimetableBlock] {
        guard let first = blocks.map(\.startMinute).min(), let last = blocks.map(\.endMinute).max(), m > first, m < last else { return blocks }
        return squeezed ? fit(blocks, from: m, to: last) : blocks.compactMap { b in var b = b; guard b.endMinute > m else { return nil }; b.startMinute = max(b.startMinute, m); return b.minutes >= 5 ? b : nil }
    }
    private static func fit(_ blocks: [TimetableBlock], from a: Int, to z: Int) -> [TimetableBlock] {
        let first = blocks.map(\.startMinute).min()!, last = blocks.map(\.endMinute).max()!, scale = Double(z - a) / Double(last - first)
        func at(_ m: Int) -> Int { a + Int((Double(m - first) * scale).rounded()) }
        return blocks.map { var b = $0; b.startMinute = at($0.startMinute); b.endMinute = max(b.startMinute + 1, at($0.endMinute)); return b }
    }

    // MARK: Showing them

    /// What lies ahead, soonest first: the same break in two timetables once, and days next to each other with one name as one.
    public static func ahead(_ d: AppData, from today: LocalDate, zone: TimeZone) -> [SpecialDays] {
        var out: [SpecialDays] = []
        var all = d.timetables.filter { $0.archivedAt == nil }.flatMap(\.exceptions).filter { $0.end >= today && $0.kind != .positionOverride }.map { (e: ScheduleException) in
            SpecialDays(kind: e.kind == .closed ? .closed : .changed, name: e.name.isEmpty ? (e.kind == .closed ? "No school" : "Special day") : e.name, start: e.start, end: e.end, exceptions: [e.id]) }
        all += d.events.filter { $0.deletedAt == nil && $0.category == .school && $0.allDay && $0.recurrence == nil && $0.source == .manual && SchoolCalendar.read($0.title, "")?.0 == .closed }.map { e in
            let w = e.wall ?? EventClock.wall(of: e, zone: zone); return SpecialDays(kind: .closed, name: e.title, start: w.start.day, end: w.end.day, exceptions: [e.id]) }.filter { $0.end >= today }
        for e in all.sorted(by: { ($0.start, $0.name) < ($1.start, $1.name) }) {
            // Over a weekend too: Friday and Monday of one exam week belong together.
            if let i = out.lastIndex(where: { $0.name == e.name && $0.kind == e.kind }), out[i].end.days(until: e.start) <= 1 || out[i].end.weekday == 6 && out[i].end.days(until: e.start) <= 3 {
                out[i].end = max(out[i].end, e.end); out[i].exceptions.formUnion(e.exceptions)
            } else { out.append(e) }
        }
        return out
    }
    /// The break or holiday a day lies in.
    public static func closure(on day: LocalDate, in d: AppData, zone: TimeZone) -> SpecialDays? { ahead(d, from: day, zone: zone).first { $0.kind == .closed && $0.start <= day } }

    /// The name of the break each of these days lies in.
    public static func closed(_ days: [LocalDate], in d: AppData, zone: TimeZone) -> [LocalDate: String] {
        guard let first = days.min() else { return [:] }
        let all = ahead(d, from: first, zone: zone).filter { $0.kind == .closed }
        return Dictionary(uniqueKeysWithValues: days.compactMap { n in all.first { $0.start <= n && n <= $0.end }.map { (n, $0.name) } })
    }

    // MARK: Usual breaks

    public struct Usual: Equatable, Sendable, Identifiable { public var name: String, start: LocalDate, end: LocalDate; public var id: String { name } }
    /// Dates to begin from, for schools in the United States. Every school decides its own, so they are only filled into a form.
    public static func usual(from today: LocalDate) -> [Usual] {
        func on(_ weekday: Int, notBefore d: LocalDate) -> LocalDate { d.adding(days: (weekday - d.weekday + 7) % 7) }
        func make(_ y: Int) -> [Usual] {
            let thursday = on(5, notBefore: LocalDate(year: y, month: 11, day: 22)), winter = on(2, notBefore: LocalDate(year: y, month: 12, day: 19)), spring = on(2, notBefore: LocalDate(year: y, month: 3, day: 22))
            return [Usual(name: "Thanksgiving break", start: thursday.adding(days: -1), end: thursday.adding(days: 1)), Usual(name: "Winter break", start: winter, end: winter.adding(days: 11)),
                    Usual(name: "Spring break", start: spring, end: spring.adding(days: 4)), Usual(name: "Summer break", start: on(2, notBefore: LocalDate(year: y, month: 6, day: 8)), end: on(6, notBefore: LocalDate(year: y, month: 8, day: 14)))]
        }
        var seen = Set<String>()
        return (make(today.year - 1) + make(today.year) + make(today.year + 1)).filter { $0.end >= today }.sorted { $0.start < $1.start }.filter { seen.insert($0.name).inserted }
    }
    /// A usual break that has come, or begins within three days, while the timetable still has classes in it and no schoolwork is due: worth asking about, never assumed.
    public static func question(_ d: AppData, today: LocalDate, zone: TimeZone) -> Usual? {
        guard let u = usual(from: today).first, today.adding(days: 3) >= u.start, d.preferences.breaksRefused?.contains(key(u)) != true else { return nil }
        let from = max(today, u.start), days = (0...from.days(until: u.end)).map { from.adding(days: $0) }
        guard !ahead(d, from: today, zone: zone).contains(where: { $0.kind == .closed && $0.start <= u.end && $0.end >= from }) else { return nil }
        guard days.contains(where: { TimetableEngine.day($0, in: d.timetables, zone: zone).blocks.contains(where: \.isClass) }) else { return nil }
        var c = Calendar(identifier: .gregorian); c.timeZone = zone
        let works = d.assignments.contains { a in a.deletedAt == nil && a.schoologyID != nil && a.dueDate.map { let n = DueDate.day($0, hasTime: a.hasTime, calendar: c); return n >= from && n <= u.end } == true }
        return works ? nil : u
    }
    public static func refuse(_ u: Usual, in d: inout AppData) { d.preferences.breaksRefused = Array(((d.preferences.breaksRefused ?? []).filter { $0 != key(u) } + [key(u)]).suffix(12)) }
    private static func key(_ u: Usual) -> String { "\(u.name) \(u.start.year)" }
}

// MARK: From a school's own calendar

/// One entry of a school's published calendar, as far as it changes the school day.
public struct SchoolCalendarDay: Identifiable, Equatable, Sendable {
    public enum Kind: Equatable, Sendable { case closed, leavesEarly(Int?), startsLate(Int?), exams }
    public var id: UUID, kind: Kind, name: String, start: LocalDate, end: LocalDate
    /// Clear enough to be ticked from the start.
    public var isSure: Bool
}

public enum SchoolCalendar {
    /// The days in a feed that change the school day, in order. Games, concerts and meetings are left out.
    public static func days(_ feed: ParsedFeed, zone: TimeZone, from today: LocalDate) -> [SchoolCalendarDay] {
        var out: [SchoolCalendarDay] = []
        for i in feed.items.filter({ !$0.cancelled }).sorted(by: { ($0.start, $0.key) < ($1.start, $1.key) }) {
            guard let (kind, sure) = read(i.title, i.details) else { continue }
            let a = LocalDate(i.start, zone: zone), z = max(a, i.end > i.start ? LocalDate(i.end.addingTimeInterval(-1), zone: zone) : a)
            guard z >= today, a.days(until: z) <= 120 else { continue }
            var k = kind
            // A timed "Early dismissal" says when by when it begins.
            if !i.allDay { let m = Self.minute(i.start, zone); if case .leavesEarly(nil) = k, m >= 600 { k = .leavesEarly(m) }; if case .startsLate(nil) = k, m >= 480 { k = .startsLate(m) } }
            let name = tidy(i.title)
            if let l = out.lastIndex(where: { $0.name == name && $0.kind == k }), out[l].end.days(until: a) <= 1 || out[l].end.weekday == 6 && out[l].end.days(until: a) <= 3 { out[l].end = max(out[l].end, z); continue }
            // The same entry keeps its identity when the calendar is read again.
            out.append(SchoolCalendarDay(id: stable("\(i.uid)|\(i.instance ?? "")"), kind: k, name: name, start: a, end: z, isSure: sure))
        }
        return out
    }
    private static func minute(_ d: Date, _ zone: TimeZone) -> Int { var c = Calendar(identifier: .gregorian); c.timeZone = zone; let p = c.dateComponents([.hour, .minute], from: d); return (p.hour ?? 0) * 60 + (p.minute ?? 0) }
    static func stable(_ s: String) -> UUID { let h = Array(SHA256.hash(data: Data(("nexus-school-day|" + s).utf8)).prefix(16)); return UUID(uuid: (h[0], h[1], h[2], h[3], h[4], h[5], (h[6] & 0x0F) | 0x50, h[7], (h[8] & 0x3F) | 0x80, h[9], h[10], h[11], h[12], h[13], h[14], h[15])) }
    private static func has(_ t: String, _ p: String) -> Bool { t.range(of: p, options: [.regularExpression, .caseInsensitive]) != nil }
    private static func tidy(_ t: String) -> String {
        let s = t.replacingOccurrences(of: #"\s*[-–—:(]*\s*\(?(no school|school closed|schools closed|no classes)( for students)?\)?\s*$"#, with: "", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: .whitespaces)
        return String((s.isEmpty ? t : s).prefix(60))
    }
    static func read(_ title: String, _ details: String) -> (SchoolCalendarDay.Kind, sure: Bool)? {
        let t = title.replacingOccurrences(of: "’", with: "'")
        if has(t, #"\b(early (release|dismissal|out)|half[- ]day|minimum day|noon dismissal|(abbreviated|shortened) day)\b"#) { return (.leavesEarly(time(t) ?? time(details)), true) }
        if has(t, #"\b(late (start|arrival)|delayed (start|opening)|\d-hour delay)\b"#) { return (.startsLate(time(t) ?? time(details)), true) }
        if has(t, #"\b(no school|no classes|schools? closed|non-?student day|student holiday)\b"#) { return (.closed, true) }
        // A concert in the holidays, the day after them, and what is due then are not days off.
        if has(t, #"\b(resumes?|returns?|back to school|first day (of|back)|last day (of|before)|concert|party|practice|game|tournament|meeting|sale|fair|drive|dance|performance|camp|homework|club|trip|registration|begins|starts|ends)\b"#) { return nil }
        if has(t, #"\b((teacher|staff|faculty) (work ?day|in-?service|development|training)|in-?service day|professional (development|learning)( day)?|institute day|(thanksgiving|winter|christmas|holiday|spring|fall|autumn|summer|mid-?winter|february|april|easter) (break|recess|vacation|holidays?)|school holiday)\b"#) { return (.closed, true) }
        if has(t, #"\b(labor day|columbus day|indigenous peoples'? day|veterans'? day|thanksgiving( day)?|christmas( day| eve)?|new year'?s( day| eve)?|martin luther king|mlk|presidents'? day|memorial day|juneteenth|independence day|good friday|easter monday|yom kippur|rosh hashanah|lunar new year|diwali|eid)\b"#) { return (.closed, false) }
        if has(t, #"\b(final exams?|finals( week)?|mid-?terms?( exams?)?|exam (week|days?)|semester exams?)\b"#), !has(t, #"\b(review|study|make-?up)\b"#) { return (.exams, false) }
        return nil
    }
    /// "12:30", "12:30pm", "1 PM", "noon". In the hours a school day can end or begin in.
    static func time(_ t: String) -> Int? {
        if has(t, #"\bnoon\b"#) { return 720 }
        guard let r = t.range(of: #"\b(\d{1,2})(:\d{2})?\s*([ap])\.?m\b|\b\d{1,2}:\d{2}\b"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let s = t[r].lowercased(), n = s.split { !$0.isNumber }.compactMap { Int($0) }
        guard var h = n.first, h <= 23 else { return nil }; let m = n.count > 1 ? n[1] : 0; guard m < 60 else { return nil }
        if s.contains("p"), h < 12 { h += 12 } else if !s.contains("a"), h < 7 { h += 12 }
        return h * 60 + m
    }

    /// Puts the chosen days in. What an earlier import had put in and is not among them any more goes, what is there again is replaced, so reading the
    /// same calendar twice changes nothing. Days the student made are not touched.
    public static func apply(_ chosen: [SchoolCalendarDay], replacing old: [UUID] = [], in d: inout AppData, zone: TimeZone) -> [UUID] {
        SchoolDays.remove(Set(old), in: &d)
        var made: [UUID] = []
        for c in chosen {
            let before = Set(d.timetables.flatMap { $0.exceptions.map(\.id) })
            switch c.kind {
            case .closed: SchoolDays.close(c.name, from: c.start, to: c.end, id: c.id, in: &d, zone: zone); made.append(c.id); continue
            case .leavesEarly(let m): SchoolDays.change(c.name, from: c.start, to: c.end, m.map { .leaves(at: $0, squeezed: true) } ?? .named, in: &d, zone: zone)
            case .startsLate(let m): SchoolDays.change(c.name, from: c.start, to: c.end, m.map { .begins(at: $0, squeezed: true) } ?? .named, in: &d, zone: zone)
            case .exams: SchoolDays.change(c.name, from: c.start, to: c.end, .named, in: &d, zone: zone)
            }
            made += d.timetables.flatMap { $0.exceptions.map(\.id) }.filter { !before.contains($0) }
        }
        return made
    }
}

// MARK: Filling one in

/// A break, a short day or a week of exams while a person is describing it. Both apps fill in the same one.
public struct SchoolDayDraft: Identifiable, Equatable, Sendable {
    public enum Kind: String, CaseIterable, Sendable { case off = "Day off", short = "Short day", other = "Exams" }
    public let id = UUID()
    public var kind = Kind.off, name = "", from: LocalDate, to: LocalDate
    public var late = false { didSet { if late != oldValue { minute = late ? 600 : 750 } } }
    public var minute = 750, squeezed = true, shape: UUID?, waits: Bool?
    public init(name: String, from: LocalDate, to: LocalDate) { self.name = name; self.from = from; self.to = to }
    public init(on d: LocalDate, kind: Kind = .off) { self.kind = kind; from = d; to = d }
    /// What it is called when nothing is typed.
    public var usualName: String { switch kind { case .off: "No school"; case .short: late ? "Late start" : "Early dismissal"; case .other: "Exams" } }
    public func apply(to d: inout AppData, zone: TimeZone) {
        let typed = name.trimmingCharacters(in: .whitespaces), n = typed.isEmpty ? usualName : typed
        switch kind {
        case .off: SchoolDays.close(n, from: from, to: to, rotation: waits.map { $0 ? .pause : .keep }, in: &d, zone: zone)
        case .short: SchoolDays.change(n, from: from, to: to, late ? .begins(at: minute, squeezed: squeezed) : .leaves(at: minute, squeezed: squeezed), in: &d, zone: zone)
        case .other: SchoolDays.change(n, from: from, to: to, shape.map { .follows($0) } ?? .named, in: &d, zone: zone)
        }
    }
    /// The first day of school afterwards and which day of the rotation it is, so a choice can be seen before it is made.
    public func back(in d: AppData, zone: TimeZone) -> (LocalDate, String)? {
        var d = d; apply(to: &d, zone: zone)
        for n in 1...110 { let r = TimetableEngine.day(to.adding(days: n), in: d.timetables, zone: zone); if r.state == .school { return r.label.map { (r.date, $0) } } }
        return nil
    }
}
