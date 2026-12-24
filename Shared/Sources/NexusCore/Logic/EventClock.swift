import Foundation

// What an event's time means. Three kinds, never mixed:
//   a date          an all-day event: "25 December". It is that date on every clock.
//   a written time  "16:00 on the 23rd", on the school's clock. Everything made by hand, and feed entries that name no zone.
//   a moment        a feed entry or Apple Calendar event that names an exact instant. It reads differently in each zone.
// The first two carry `EventItem.wall`, which is the truth; their `start`, `end`, `skipped` and `until` are only that text worked out as
// moments on one clock, for code that compares moments. A moment has no `wall` and is never rewritten. See docs/architecture.md.

/// A date and a time of day with no zone attached, to the minute: "2026-12-23T16:00".
public struct WallTime: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    public var day: LocalDate
    /// Minutes after midnight, 0..<1440.
    public var minute: Int

    public init(_ day: LocalDate, minute: Int = 0) { self.init(total: day.dayNumber * 1440 + minute) }
    /// Minutes since 1970-01-01 00:00 on the wall clock. Arithmetic here never meets a clock change.
    public init(total: Int) {
        let d = total >= 0 ? total / 1440 : (total - 1439) / 1440
        day = LocalDate(dayNumber: d); minute = total - d * 1440
    }
    public init(_ date: Date, zone: TimeZone) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        day = LocalDate(year: c.year!, month: c.month!, day: c.day!); minute = c.hour! * 60 + c.minute!
    }
    /// Reads "yyyy-MM-dd" (midnight) or "yyyy-MM-ddTHH:mm"; anything else, or a date that does not exist, is nil.
    public init?(_ text: String) {
        guard let day = LocalDate(String(text.prefix(10))) else { return nil }
        if text.count == 10 { self.day = day; minute = 0; return }
        let time = Array(text.dropFirst(10))
        guard time.count == 6, time[0] == "T", time[3] == ":", let h = Int(String(time[1...2])), let m = Int(String(time[4...5])),
              (0..<24).contains(h), (0..<60).contains(m) else { return nil }
        self.day = day; minute = h * 60 + m
    }

    public var total: Int { day.dayNumber * 1440 + minute }
    public func adding(minutes: Int) -> WallTime { WallTime(total: total + minutes) }
    /// The moment this is in `zone`. A time the clocks skip is the next one that exists; one that happens twice is the first.
    public func instant(in zone: TimeZone) -> Date { day.instant(minute: minute, in: zone) }
    public var description: String { String(format: "%@T%02d:%02d", day.description, minute / 60, minute % 60) }
    public static func < (a: WallTime, b: WallTime) -> Bool { a.total < b.total }

    public init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let value = WallTime(text) else { throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not a date and time")) }
        self = value
    }
    public func encode(to encoder: Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(description) }
}

/// An event's times as they were written. For an all-day event both are dates (midnight) and `end` is the last day, included.
public struct EventWall: Codable, Equatable, Sendable {
    public var start: WallTime
    public var end: WallTime
    /// Repeats removed from the series. A series never happens twice in a day, so the date is what identifies one: changing the
    /// time of a series, on this side or the other, cannot bring a deleted repeat back.
    public var skipped: [WallTime]?
    /// The last day it can happen, included.
    public var until: LocalDate?
    /// Set when an older version's moments were read on this Mac's clock without knowing where they were written: the zone that was
    /// assumed. Cleared once the person confirms or corrects it, or changes the time.
    public var assumed: String?
    /// With `assumed`: the exact moment the older version ended the series at, so the other reading of it is exact too.
    var assumedUntil: Date?
    public init(start: WallTime, end: WallTime, skipped: [WallTime]? = nil, until: LocalDate? = nil) {
        self.start = start; self.end = max(start, end); self.skipped = skipped; self.until = until
    }
    func skips(_ day: LocalDate) -> Bool { skipped?.contains { $0.day == day } == true }
}

public enum EventClock {
    /// The clock written times are on: the school's, or this Mac's until a school zone is known.
    public static func zone(_ data: AppData) -> TimeZone { SchoolTime.zone(data.preferences) ?? Calendar.current.timeZone }

    /// Whether an event is written on a clock rather than being an exact moment.
    public static func isWritten(_ e: EventItem) -> Bool { e.wall != nil || e.allDay || CalendarSync.isShared(e) }

    /// The written form of an event that only has moments, read on `zone`.
    public static func wall(of e: EventItem, zone: TimeZone) -> EventWall {
        var start = WallTime(e.start, zone: zone), end = WallTime(max(e.end, e.start), zone: zone)
        if e.allDay {
            // A feed's all-day entry ends at the midnight after its last day; one made by hand ends on its last day.
            if !CalendarSync.isShared(e), end.minute == 0, end.day > start.day { end = WallTime(end.day.adding(days: -1)) }
            start.minute = 0; end.minute = 0
        }
        // A series used to end at a moment; one that ends before that day's repeat has its last day the day before.
        let until = e.recurrence?.until.map { lastDay(before: $0, at: start.minute, zone: zone) }
        return EventWall(start: start, end: end, skipped: e.skipped?.map { WallTime($0, zone: zone) }, until: until)
    }

    private static func lastDay(before moment: Date, at minute: Int, zone: TimeZone) -> LocalDate {
        let t = WallTime(moment, zone: zone)
        return t.minute < minute ? t.day.adding(days: -1) : t.day
    }

    /// Works the moments out again from the written times.
    public static func derive(_ e: inout EventItem, zone: TimeZone) {
        guard let w = e.wall else { return }
        e.start = w.start.instant(in: zone)
        e.end = max(e.start, w.end.instant(in: zone))
        e.skipped = w.skipped?.map { $0.instant(in: zone) }
        e.recurrence?.until = w.until?.instant(minute: 23 * 60 + 59, in: zone)
    }

    public static func derive(_ data: inout AppData, zone: TimeZone) {
        for i in data.events.indices where data.events[i].wall != nil { derive(&data.events[i], zone: zone) }
    }

    /// Brings the written times and the moments of changed events back together. A change that touched only moments (a date picker)
    /// is written down on `zone`; otherwise the written times win.
    static func settle(before: AppData, after data: inout AppData, zone: TimeZone) {
        guard before.events != data.events else { return }
        let old = Dictionary(before.events.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for i in data.events.indices {
            let was = old[data.events[i].id]
            if was != data.events[i] { settle(&data.events[i], was: was, zone: zone) }
        }
    }

    static func settle(_ e: inout EventItem, was: EventItem?, zone: TimeZone) {
        guard isWritten(e) else { return }
        if e.recurrence != nil, e.recurrence?.weekStart == nil { e.recurrence?.weekStart = Calendar.current.firstWeekday == 2 ? 2 : 1 }
        guard var w = e.wall else { e.wall = wall(of: e, zone: zone); return derive(&e, zone: zone) }
        if let was, was.wall == e.wall {
            let read = wall(of: e, zone: zone)
            if e.start != was.start || e.allDay != was.allDay { w.start = read.start; w.assumed = nil }
            if e.end != was.end || e.allDay != was.allDay { w.end = read.end; w.assumed = nil }
            if e.skipped != was.skipped { w.skipped = read.skipped }
            if e.recurrence?.until != was.recurrence?.until { w.until = read.until }
        }
        if e.allDay { w.start.minute = 0; w.end.minute = 0 }
        w.end = max(w.start, w.end)
        if w.assumed == nil || w.until != was?.wall?.until { w.assumedUntil = nil }
        if w.skipped?.isEmpty == true { w.skipped = nil }
        if e.recurrence == nil { w.until = nil }
        e.wall = w
        derive(&e, zone: zone)
    }

    // MARK: Times read on this Mac's clock without knowing where they were written

    /// Events whose written time is an assumption made when they were brought over from an older version (see `EventWall.assumed`).
    public static func unconfirmed(_ data: AppData) -> [EventItem] {
        data.events.filter { $0.deletedAt == nil && $0.wall?.assumed != nil }
    }

    /// What an unconfirmed event's time is if it was entered on the school's clock instead.
    public static func alternative(_ e: EventItem, school: TimeZone) -> EventWall? {
        guard var w = e.wall, let assumed = w.assumed.flatMap(TimeZone.init(identifier:)) else { return nil }
        func other(_ t: WallTime) -> WallTime { WallTime(t.instant(in: assumed), zone: school) }
        let start = other(w.start)
        if let moment = w.assumedUntil { w.until = lastDay(before: moment, at: start.minute, zone: school) }
        else if let last = w.until { w.until = other(WallTime(last, minute: w.start.minute)).day }
        w.skipped = w.skipped?.map(other)
        w.end = other(w.end); w.start = start; w.assumed = nil; w.assumedUntil = nil
        return w
    }

    /// The person's answer: the times are right as they read now, or they were entered on the school's clock.
    public static func confirm(asShown: Bool, in data: inout AppData) {
        let zone = zone(data)
        for i in data.events.indices where data.events[i].wall?.assumed != nil {
            if asShown { data.events[i].wall?.assumed = nil; data.events[i].wall?.assumedUntil = nil } else {
                let was = data.events[i].wall!
                data.events[i].wall = alternative(data.events[i], school: zone) ?? was
                let days = was.start.day.days(until: data.events[i].wall!.start.day)
                if days != 0, let chosen = data.events[i].recurrence?.weekdays { data.events[i].recurrence?.weekdays = RecurrenceRule.shifted(chosen, by: days) }
            }
            derive(&data.events[i], zone: zone)
        }
    }

    // MARK: Repeats

    /// The repeats of an event that touch [from, to), in minutes on its own clock. Nothing here knows about zones or clock changes, and
    /// `NexusExtension/src/core/events.js` does the same (`Contracts/event-vectors.json`).
    public static func occurrences(_ e: EventItem, _ w: EventWall, from lo: Int, to hi: Int) -> [(start: WallTime, end: WallTime)] {
        let length = w.end.total - w.start.total
        let covers = e.allDay ? length + 1440 : length                      // an all-day event covers its last day entirely
        func overlaps(_ s: Int) -> Bool { s < hi && (s + covers > lo || s >= lo) }
        func make(_ s: Int) -> (start: WallTime, end: WallTime) { (WallTime(total: s), WallTime(total: s + length)) }
        let first = w.start.total
        guard let rule = e.recurrence else { return overlaps(first) ? [make(first)] : [] }
        let interval = max(1, rule.interval), skipped = Set((w.skipped ?? []).map(\.day.dayNumber))
        let last = w.until.map { $0.dayNumber * 1440 + 1439 } ?? Int.max
        var out: [(start: WallTime, end: WallTime)] = [], count = 0
        let firstDay = w.start.day.dayNumber, time = w.start.minute
        func emit(_ day: Int) { if !skipped.contains(day), overlaps(day * 1440 + time) { out.append(make(day * 1440 + time)) }; count += 1 }

        if rule.frequency == .weekly, let days = rule.weekdays, !days.isEmpty {
            let weekStart = rule.weekStart == 2 ? 2 : 1
            var base = firstDay - (w.start.day.weekday - weekStart + 7) % 7
            while count < 5000, base * 1440 < hi, base * 1440 <= last {
                for weekday in Set(days).sorted() {
                    let day = base + (weekday - weekStart + 7) % 7
                    if day >= firstDay, day * 1440 + time <= last { emit(day) }
                }
                base += 7 * interval
            }
            return out.sorted { $0.start < $1.start }
        }
        var day = firstDay
        while count < 5000, day * 1440 + time < hi, day * 1440 + time <= last {
            emit(day)
            switch rule.frequency {
            case .daily: day += interval
            case .weekly: day += 7 * interval
            case .weekdays: repeat { day += 1 } while [1, 7].contains(LocalDate(dayNumber: day).weekday)
            // Measured from the first date, so a repeat on the 31st does not drift.
            case .monthly: day = w.start.day.adding(months: count * interval).dayNumber
            case .yearly: day = w.start.day.adding(months: count * interval * 12).dayNumber
            }
        }
        return out
    }
}

extension LocalDate {
    /// The same day of the month `months` later, or the last day of a shorter month.
    public func adding(months: Int) -> LocalDate {
        let t = year * 12 + month - 1 + months
        let y = t >= 0 ? t / 12 : (t - 11) / 12
        let m = t - y * 12 + 1
        return LocalDate(year: y, month: m, day: min(day, LocalDate.daysIn(month: m, year: y)))
    }
}
