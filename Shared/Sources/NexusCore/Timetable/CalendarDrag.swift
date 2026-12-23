import Foundation

/// What a drag on a calendar means, apart from any screen: where the pointer went down and is now, and the times that gives. Steps are
/// fifteen minutes. The extension does the same (`events.js`; both answer `Contracts/calendar-drag-vectors.json`).
public enum CalendarDrag {
    public static let step = 15
    private static let day = 1440

    private static func near(_ minutes: Double) -> Int { Int((minutes / Double(step) + 0.5).rounded(.down)) * step }
    private static func within(_ minute: Double) -> Double { max(0, min(Double(day), minute)) }
    private static func floor(_ minute: Double) -> Int { min(day - step, Int(within(minute)) / step * step) }

    /// Moves an event (one repeat of it) by what the pointer moved. `minutes` is nil where there are no hours, as in the month.
    /// Grabbed on its first day, it stays on the day it is dropped on.
    public static func move(start: WallTime, end: WallTime, allDay: Bool, grabbedOn grab: LocalDate, to target: LocalDate, minutes: Double?) -> (start: WallTime, end: WallTime) {
        let days = grab.days(until: target)
        var s = start.total + days * day
        if !allDay, let minutes {
            s += near(minutes)
            if start.day == grab { s = max(target.dayNumber * day, min(target.dayNumber * day + day - step, s)) }
        }
        return (WallTime(total: s), WallTime(total: s + end.total - start.total))
    }

    /// Puts the end at a minute of `day`, at least one step after the start.
    public static func end(start: WallTime, on date: LocalDate, minute: Double) -> WallTime {
        WallTime(total: max(start.total + step, date.dayNumber * day + near(within(minute))))
    }

    /// Draws a new event from one minute of a day to another, in either direction; a press without a drag (`to` nil) is an hour.
    public static func create(on date: LocalDate, from: Double, to: Double?) -> (start: WallTime, end: WallTime) {
        let zero = date.dayNumber * day
        guard let to else { let s = zero + floor(from); return (WallTime(total: s), WallTime(total: s + 60)) }
        let lo = floor(min(from, to)), hi = max(lo + step, Int((within(max(from, to)) / Double(step)).rounded(.up)) * step)
        return (WallTime(total: zero + lo), WallTime(total: zero + hi))
    }
}

/// The days a calendar view shows.
public enum CalendarDays {
    /// The first day of the week holding `day`, for weeks that begin on `weekStart` (1 = Sunday, 2 = Monday).
    public static func weekStart(_ day: LocalDate, weekStart: Int) -> LocalDate { day.adding(days: -((day.weekday - weekStart + 7) % 7)) }
    /// Whole weeks covering the month of `day`.
    public static func month(_ day: LocalDate, weekStart start: Int) -> [LocalDate] {
        let first = LocalDate(year: day.year, month: day.month, day: 1)
        let last = LocalDate(year: day.year, month: day.month, day: LocalDate.daysIn(month: day.month, year: day.year))
        let from = weekStart(first, weekStart: start), to = weekStart(last, weekStart: start).adding(days: 6)
        return (0...from.days(until: to)).map { from.adding(days: $0) }
    }
    /// The days of a week view with room for `count`: the whole week, or a run of fewer days beginning at `day`.
    public static func week(_ day: LocalDate, weekStart start: Int, count: Int = 7) -> [LocalDate] {
        let from = count >= 7 ? weekStart(day, weekStart: start) : day
        return (0..<min(7, max(1, count))).map { from.adding(days: $0) }
    }
}
