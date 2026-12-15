import Foundation

// The numbers behind Schedule's day timeline: where an entry sits on the day, how overlapping entries share
// the width, which hours to show, and where "now" is. All of it is wall-clock time in the zone the day is in
// (the school's zone for Schedule), so a day always reads the way its bells ring, whatever the Mac's zone is.

public struct TimelineEntry: Equatable, Identifiable, Sendable {
    public var id: String
    public var start: Date
    public var end: Date
    public init(id: String, start: Date, end: Date) { self.id = id; self.start = start; self.end = end }
}

public struct TimelinePlacement: Equatable, Identifiable, Sendable {
    public var id: String
    /// Minutes after midnight on the wall clock, clipped to the day.
    public var startMinute: Int
    public var endMinute: Int
    /// Which column of the entries that overlap it, and how many columns they share.
    public var lane: Int
    public var laneCount: Int
    public var minutes: Int { endMinute - startMinute }
    /// The entry began before this day, or ends after it.
    public var continuesFromBefore = false
    public var continuesAfter = false
}

public enum DayTimeline {
    /// Wall-clock minutes after midnight of `instant` on `day` in `zone`: 0 before the day, 1440 after it.
    public static func minute(of instant: Date, on day: LocalDate, zone: TimeZone) -> Int {
        let local = LocalDate(instant, zone: zone)
        if local < day { return 0 }
        if local > day { return 24 * 60 }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let c = calendar.dateComponents([.hour, .minute], from: instant)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    /// Places entries on the day. Entries that share time sit side by side; entries that merely touch do not.
    /// Nothing is dropped or moved: an entry that overlaps another simply gets a narrower column.
    public static func place(_ entries: [TimelineEntry], on day: LocalDate, zone: TimeZone, minimumMinutes: Int = 0) -> [TimelinePlacement] {
        let dayStart = day.instant(minute: 0, in: zone), dayEnd = day.adding(days: 1).instant(minute: 0, in: zone)
        let inDay = entries.filter { $0.start < dayEnd && ($0.end > dayStart || $0.start >= dayStart) }
        var items: [TimelinePlacement] = []
        for e in inDay.sorted(by: { ($0.start, $0.end, $0.id) < ($1.start, $1.end, $1.id) }) {
            let s = minute(of: e.start, on: day, zone: zone)
            var f = minute(of: e.end, on: day, zone: zone)
            // An empty entry still takes a sliver, so it is never invisible.
            if f <= s { f = min(24 * 60, s + 1) }
            var p = TimelinePlacement(id: e.id, startMinute: s, endMinute: f, lane: 0, laneCount: 1)
            p.continuesFromBefore = e.start < dayStart
            p.continuesAfter = e.end > dayEnd
            items.append(p)
        }
        // Clusters of entries that chain together by overlap share one set of lanes.
        var result: [TimelinePlacement] = []
        var cluster: [TimelinePlacement] = []
        var laneEnds: [Int] = []
        var clusterEnd = -1
        func flush() {
            let count = max(1, laneEnds.count)
            result += cluster.map { var p = $0; p.laneCount = count; return p }
            cluster = []; laneEnds = []
        }
        for var p in items {
            // A very short entry still needs room to be read, so it counts as `minimumMinutes` long when
            // deciding who shares a column. Its own length is never changed.
            let room = max(p.endMinute, p.startMinute + minimumMinutes)
            if p.startMinute >= clusterEnd && !cluster.isEmpty { flush() }
            if let free = laneEnds.firstIndex(where: { $0 <= p.startMinute }) {
                laneEnds[free] = room; p.lane = free
            } else {
                p.lane = laneEnds.count; laneEnds.append(room)
            }
            cluster.append(p)
            clusterEnd = max(clusterEnd, room)
        }
        flush()
        return result
    }

    /// The hours worth showing by default: everything scheduled with a little room either side, rounded out to
    /// whole hours, and never less than `minimumHours`. A day with nothing on it shows a normal daytime window.
    public static func visibleRange(_ placements: [TimelinePlacement], padding: Int = 30, minimumHours: Int = 6,
                                    empty: ClosedRange<Int> = 8 * 60...17 * 60) -> (start: Int, end: Int) {
        guard let first = placements.map(\.startMinute).min(), let last = placements.map(\.endMinute).max() else {
            return (empty.lowerBound, empty.upperBound)
        }
        var start = max(0, (first - padding) / 60 * 60)
        var end = min(24 * 60, ((last + padding) + 59) / 60 * 60)
        let minimum = minimumHours * 60
        if end - start < minimum {
            let extra = minimum - (end - start)
            start = max(0, start - extra / 2)
            end = min(24 * 60, start + minimum)
            start = max(0, end - minimum)
        }
        return (start, end)
    }

    /// Where the current time is on `day`, in fractional minutes after midnight. Nil unless `now` really is on
    /// that day in `zone`, so no other date shows a current-time line.
    public static func nowMinute(_ now: Date, on day: LocalDate, zone: TimeZone) -> Double? {
        guard LocalDate(now, zone: zone) == day else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let c = calendar.dateComponents([.hour, .minute, .second], from: now)
        return Double((c.hour ?? 0) * 60 + (c.minute ?? 0)) + Double(c.second ?? 0) / 60
    }

    /// Stretches of the visible hours with nothing in them, for drawing the gaps between classes.
    public static func gaps(_ placements: [TimelinePlacement], from: Int, to: Int) -> [(start: Int, end: Int)] {
        var gaps: [(Int, Int)] = []
        var cursor = from
        for p in placements.sorted(by: { $0.startMinute < $1.startMinute }) {
            if p.startMinute > cursor { gaps.append((cursor, min(p.startMinute, to))) }
            cursor = max(cursor, p.endMinute)
        }
        if cursor < to { gaps.append((cursor, to)) }
        return gaps.filter { $0.1 > $0.0 }.map { (start: $0.0, end: $0.1) }
    }
}

/// What the school day looks like right now, for the compact summary. Only the facts: nothing is estimated.
public struct ScheduleStatus: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        /// The date shown is not today in the school's zone, so there is no "now".
        case notToday
        case noTimetable
        case closed(String?)
        case noSchool
        case nothingScheduled
        case beforeSchool
        case inEntry
        /// Between two entries (a gap in the day).
        case between
        case afterSchool
    }
    public var phase: Phase
    public var current: ResolvedBlock?
    /// The next entry later today.
    public var next: ResolvedBlock?
    public var minutesLeft: Int?
    public var minutesUntilNext: Int?
    /// When today is over: the first entry of the next school day.
    public var upcoming: ResolvedBlock?

    /// Passing time is not announced as an entry; the gap it fills reads as "between".
    public static func make(day: ResolvedDay, now: Date, zone: TimeZone, hasTimetable: Bool, upcoming: ResolvedBlock? = nil) -> ScheduleStatus {
        guard hasTimetable else { return ScheduleStatus(phase: .noTimetable) }
        guard LocalDate(now, zone: zone) == day.date else { return ScheduleStatus(phase: .notToday) }
        switch day.state {
        case .closed: return ScheduleStatus(phase: .closed(day.exceptionName), upcoming: upcoming)
        case .none: return ScheduleStatus(phase: .noSchool, upcoming: upcoming)
        case .school: break
        }
        let shown = day.blocks.filter { $0.block.kind != .passing }
        guard !shown.isEmpty else { return ScheduleStatus(phase: .nothingScheduled) }
        var status = ScheduleStatus(phase: .between)
        status.current = shown.first { $0.start <= now && now < $0.end }
        status.next = shown.first { $0.start > now }
        if let c = status.current {
            status.phase = .inEntry
            status.minutesLeft = max(1, Int(ceil(c.end.timeIntervalSince(now) / 60)))
        } else if status.next == nil {
            status.phase = .afterSchool
            status.upcoming = upcoming
        } else if shown.allSatisfy({ $0.start > now }) {
            status.phase = .beforeSchool
        }
        if let n = status.next { status.minutesUntilNext = max(1, Int(ceil(n.start.timeIntervalSince(now) / 60))) }
        return status
    }
}

/// Whether and how the school's clock differs from the Mac's, so Schedule can say so rather than leave it to guesswork.
public struct ZoneNote: Equatable, Sendable {
    public var school: TimeZone
    public var device: TimeZone
    public var differs: Bool

    public init(school: TimeZone, device: TimeZone, at date: Date) {
        self.school = school; self.device = device
        differs = school.secondsFromGMT(for: date) != device.secondsFromGMT(for: date)
    }

    /// How far ahead (positive) or behind the school's clock is, in minutes, compared with the Mac's.
    public func offsetMinutes(at date: Date) -> Int { (school.secondsFromGMT(for: date) - device.secondsFromGMT(for: date)) / 60 }
}
