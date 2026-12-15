import Foundation

/// A block of time set aside to work on something. An item can have many. Moving or deleting a session
/// never changes the deadline of what it is for.
public struct WorkSession: Record {
    public var id = UUID()
    public var start: Date
    public var end: Date
    /// What the session is for. At most one is set; a session with none is general study time.
    public var assignmentID: UUID?
    public var taskID: UUID?
    public var projectID: UUID?
    public var title = ""
    public var notes = ""
    public var completedAt: Date?
    /// Minutes actually worked, when the person said. Otherwise a completed session counts as planned.
    public var actualMinutes: Int?
    public var origin = Origin.manual
    public var deletedAt: Date?
    public var createdAt = Date()
    public var modifiedAt = Date()

    public enum Origin: String, Codable, Sendable { case manual, suggested }

    public init(start: Date, end: Date) { self.start = start; self.end = max(end, start) }

    public var plannedMinutes: Int { Int((end.timeIntervalSince(start) / 60).rounded()) }
    public var isCompleted: Bool { completedAt != nil }
    /// What counts as worked for the remaining-effort sum.
    public var workedMinutes: Int { completedAt == nil ? 0 : (actualMinutes ?? plannedMinutes) }
    public var interval: DateInterval { DateInterval(start: start, end: end) }
}

/// When you are normally able to work, per weekday (1 = Sunday … 7 = Saturday, like `Calendar`).
/// Free time on a calendar is not work time, so this is chosen, not inferred.
public struct WeeklyAvailability: Codable, Equatable, Sendable {
    public struct Window: Codable, Equatable, Hashable, Sendable {
        /// Minutes after midnight.
        public var startMinute: Int
        public var endMinute: Int
        public init(startMinute: Int, endMinute: Int) { self.startMinute = startMinute; self.endMinute = max(endMinute, startMinute) }
        public var minutes: Int { endMinute - startMinute }
    }
    public var days: [Int: [Window]]
    /// True until the person has looked at it, so screens can say these are assumptions.
    public var isDefault: Bool

    public init(days: [Int: [Window]], isDefault: Bool = false) { self.days = days; self.isDefault = isDefault }

    public static let standard: WeeklyAvailability = {
        var days: [Int: [Window]] = [:]
        for weekday in 2...6 { days[weekday] = [Window(startMinute: 16 * 60, endMinute: 21 * 60)] }
        for weekday in [1, 7] { days[weekday] = [Window(startMinute: 10 * 60, endMinute: 18 * 60)] }
        return WeeklyAvailability(days: days, isDefault: true)
    }()

    public func windows(on day: Date, calendar: Calendar) -> [DateInterval] {
        let start = calendar.startOfDay(for: day)
        return (days[calendar.component(.weekday, from: start)] ?? []).compactMap { window in
            guard window.minutes > 0,
                  let from = calendar.date(byAdding: .minute, value: window.startMinute, to: start),
                  let to = calendar.date(byAdding: .minute, value: window.endMinute, to: start) else { return nil }
            return DateInterval(start: from, end: to)
        }
    }
}
