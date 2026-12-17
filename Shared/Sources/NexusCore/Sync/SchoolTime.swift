import Foundation

/// Deadlines are written in the school's local time, which is not necessarily where this Mac is.
public enum SchoolTime {
    public static func zone(_ preferences: Preferences) -> TimeZone? {
        preferences.schoolTimeZone.flatMap(TimeZone.init(identifier:))
    }

    private static func gregorian(_ zone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar
    }
    private static let utc = TimeZone(identifier: "UTC")!

    /// An all-day deadline is a calendar day, not an instant. It is anchored at noon UTC so that it
    /// stays on the same day wherever the Mac is (any zone from UTC−11 to UTC+11).
    public static func dayAnchor(year: Int, month: Int, day: Int) -> Date? {
        let calendar = gregorian(utc)
        guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)),
              calendar.component(.day, from: date) == day, calendar.component(.month, from: date) == month else { return nil }
        return date
    }

    public static func dayAnchor(_ date: Date, calendar: Calendar) -> Date {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return dayAnchor(year: parts.year!, month: parts.month!, day: parts.day!) ?? date
    }

    public static func isDayAnchor(_ date: Date) -> Bool {
        let parts = gregorian(utc).dateComponents([.hour, .minute, .second], from: date)
        return parts.hour == 12 && parts.minute == 0 && parts.second == 0
    }

    /// The calendar day a value falls on: the school's day for timed values, the written day for all-day ones.
    static func day(_ value: DueValue, zone: TimeZone?, calendar: Calendar) -> DateComponents {
        if !value.hasTime {
            return (isDayAnchor(value.date) ? gregorian(utc) : calendar).dateComponents([.year, .month, .day], from: value.date)
        }
        return (zone.map(gregorian) ?? calendar).dateComponents([.year, .month, .day], from: value.date)
    }

    public static func agree(_ a: DueValue, _ b: DueValue, zone: TimeZone?, calendar: Calendar) -> Bool {
        if a.hasTime && b.hasTime { return abs(a.date.timeIntervalSince(b.date)) < 60 }
        return day(a, zone: zone, calendar: calendar) == day(b, zone: zone, calendar: calendar)
    }

    public struct Parsed: Equatable {
        public var due: DueValue
        /// The written local time ("yyyy-MM-ddTHH:mm" or "yyyy-MM-dd"), when the source gave one.
        public var wall: String?
        /// True when the value is a real instant that no time-zone setting can change.
        public var exact: Bool
    }

    private static let wallPattern = #"^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2})(?::\d{2})?)?$"#
    static let years = 2000...2100

    /// Reads "yyyy-MM-dd", school-local "yyyy-MM-ddTHH:mm", or an absolute ISO 8601 time.
    /// Without a configured school zone a local time is kept as its day only; the Mac's zone is never assumed.
    public static func parse(_ text: String?, zone: TimeZone?) -> Parsed? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty, text.count <= 40 else { return nil }
        if text.count > 19, let date = ISO8601DateFormatter().date(from: text) {
            guard years.contains(gregorian(utc).component(.year, from: date)) else { return nil }
            return Parsed(due: DueValue(date: date, hasTime: true), wall: nil, exact: true)
        }
        guard let regex = try? NSRegularExpression(pattern: wallPattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        func number(_ i: Int) -> Int? { Range(match.range(at: i), in: text).flatMap { Int(text[$0]) } }
        guard let year = number(1), let month = number(2), let day = number(3), years.contains(year),
              let anchor = dayAnchor(year: year, month: month, day: day) else { return nil }
        let wall = String(text.prefix(16))
        guard let hour = number(4), let minute = number(5) else {
            return Parsed(due: DueValue(date: anchor, hasTime: false), wall: wall, exact: false)
        }
        guard hour < 24, minute < 60 else { return nil }
        guard let zone else { return Parsed(due: DueValue(date: anchor, hasTime: false), wall: wall, exact: false) }
        // A time skipped by daylight saving moves forward; a repeated one means its first occurrence.
        guard let date = gregorian(zone).date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))
        else { return nil }
        return Parsed(due: DueValue(date: date, hasTime: true), wall: wall, exact: false)
    }

    /// True when a source gave a time that is waiting for the school's zone to be configured.
    public static func isAwaitingZone(_ state: SourceState) -> Bool {
        state.exact != true && state.wall?.contains("T") == true && state.due?.hasTime == false
    }

    private static let preferredZones = [
        "America/Los_Angeles", "America/Denver", "America/Chicago", "America/New_York", "America/Phoenix",
        "America/Anchorage", "Pacific/Honolulu", "America/Halifax", "Europe/London", "Europe/Paris", "Asia/Dubai",
        "Asia/Kolkata", "Asia/Singapore", "Asia/Hong_Kong", "Asia/Tokyo", "Australia/Sydney", "Pacific/Auckland",
    ]

    /// Zones that match what Schoology itself showed: the same deadline as an exact instant and as
    /// printed text gives the offset. Empty until the extension has reported both.
    public static func suggestedZones(for data: AppData) -> [String] {
        let samples: [(due: Date, offset: Int)] = data.assignments.flatMap { a in
            a.sources.values.compactMap { state in
                guard state.exact == true, let due = state.due, due.hasTime, state.wall?.contains("T") == true,
                      let written = parse(state.wall, zone: utc)?.due.date else { return nil }
                return (due.date, Int((written.timeIntervalSince(due.date) / 60).rounded()) * 60)
            }
        }
        guard !samples.isEmpty else { return [] }
        return preferredZones.filter { identifier in
            guard let zone = TimeZone(identifier: identifier) else { return false }
            // Nearly all must match, so one oddly printed entry can't hide the answer.
            let matching = samples.filter { zone.secondsFromGMT(for: $0.due) == $0.offset }.count
            return matching * 10 >= samples.count * 9
        }
    }

    /// Changes the school zone and recalculates every deadline that came from a written local time.
    /// This is a correction, not a schedule change, so it raises no conflicts.
    public static func setZone(_ identifier: String?, in data: inout AppData, calendar: Calendar = .current) {
        data.preferences.schoolTimeZone = identifier.flatMap { TimeZone(identifier: $0) == nil ? nil : $0 }
        let zone = zone(data.preferences)
        for i in data.assignments.indices {
            var assignment = data.assignments[i]
            var changed = false
            for (key, var state) in assignment.sources where state.exact != true {
                guard let parsed = parse(state.wall, zone: zone), parsed.due != state.due else { continue }
                state.due = parsed.due
                state.dueChangedAt = nil
                assignment.sources[key] = state
                changed = true
            }
            // A disagreement can exist only because no zone was set, so those are looked at again too.
            guard changed || assignment.conflicts.contains(where: { $0.field == .dueDate }) else { continue }
            if !assignment.lockedFields.contains(.dueDate) {
                let states = [SyncSource.browserExtension, .ical].compactMap { assignment.sources[$0.rawValue] }
                let dues = states.filter { !isAwaitingZone($0) }.compactMap(\.due) + states.compactMap(\.due)
                if let due = dues.first(where: \.hasTime) ?? dues.first {
                    assignment.dueDate = due.date
                    assignment.hasTime = due.hasTime
                    if zone != nil && dues.allSatisfy({ agree($0, due, zone: zone, calendar: calendar) }) {
                        assignment.conflicts.removeAll { $0.field == .dueDate }
                    }
                }
            }
            data.assignments[i] = assignment
        }
    }
}
