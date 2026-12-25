import Foundation

/// The facts about a day's school timetable at a moment: where you are in it and what comes next.
public struct DaySnapshot: Equatable {
    public var day: ResolvedDay
    /// What is on right now (a class, lunch…), if anything.
    public var current: ResolvedBlock?
    /// The next class or entry today, or on the next school day when today's are over.
    public var next: ResolvedBlock?
    public var nextIsToday = true
    public var minutesLeft: Int?
    public var minutesUntilNext: Int?
    public var rotationLabel: String? { day.label }

    public static func make(_ data: AppData, now: Date, calendar: Calendar) -> DaySnapshot {
        let zone = SchoolTime.zone(data.preferences) ?? calendar.timeZone
        let today = LocalDate(now, zone: zone)
        let day = TimetableEngine.day(today, in: data.timetables, zone: zone)
        var snapshot = DaySnapshot(day: day)
        // Passing time and breaks between classes are not "next".
        let shown = day.blocks.filter { $0.block.kind != .passing }
        snapshot.current = shown.first { $0.start <= now && now < $0.end }
        if let current = snapshot.current { snapshot.minutesLeft = max(1, Int(ceil(current.end.timeIntervalSince(now) / 60))) }
        snapshot.next = shown.first { $0.start > now }
        if snapshot.next == nil {
            snapshot.nextIsToday = false
            // Far enough to see over a winter break, and over a summer when the next year is there already.
            for offset in 1...110 {
                let later = TimetableEngine.day(today.adding(days: offset), in: data.timetables, zone: zone)
                if let first = later.blocks.first(where: { $0.block.kind != .passing }) { snapshot.next = first; break }
            }
        }
        if let next = snapshot.next { snapshot.minutesUntilNext = max(0, Int(ceil(next.start.timeIntervalSince(now) / 60))) }
        return snapshot
    }
}
