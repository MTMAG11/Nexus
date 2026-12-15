import Foundation

public enum BlockKind: String, Codable, CaseIterable, Sendable {
    case classPeriod, lunch, breakTime, advisory, free, passing, other
    public var label: String {
        switch self {
        case .classPeriod: return "Class"
        case .lunch: return "Lunch"
        case .breakTime: return "Break"
        case .advisory: return "Advisory"
        case .free: return "Free period"
        case .passing: return "Passing time"
        case .other: return "Other"
        }
    }
}

/// A class you attend. It may or may not be linked to a Schoology course, and one class can fill several periods.
public struct SchoolClass: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public var name: String
    public var colorHex: String
    public var room = ""
    public var teacher = ""
    public var notes = ""
    /// A course already in Nexus Desk, chosen by you. Never guessed from a period number.
    public var courseID: UUID?
    public init(name: String, colorHex: String) { self.name = name; self.colorHex = colorHex }
}

/// One entry in a day: a period, lunch, a break… Times are minutes after midnight, school-local.
public struct TimetableBlock: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    /// "Period 1", "A block", "Lunch" … whatever the school calls it.
    public var label: String
    public var kind: BlockKind
    public var classID: UUID?
    public var startMinute: Int
    public var endMinute: Int
    public var room: String?
    public init(label: String, kind: BlockKind = .classPeriod, classID: UUID? = nil, startMinute: Int, endMinute: Int) {
        self.label = label; self.kind = kind; self.classID = classID; self.startMinute = startMinute; self.endMinute = endMinute
    }
    public var minutes: Int { endMinute - startMinute }
}

/// The shape of a day (its bell schedule and what is in each slot). Rotation days and special schedules use one each.
public struct DayTemplate: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public var name: String
    public var blocks: [TimetableBlock] = []
    public init(name: String, blocks: [TimetableBlock] = []) { self.name = name; self.blocks = blocks }
}

public struct RotationDay: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public var label: String
    public var templateID: UUID?
    public init(label: String, templateID: UUID? = nil) { self.label = label; self.templateID = templateID }
}

/// What a day that is removed or replaced does to the rotation.
public enum RotationEffect: String, Codable, CaseIterable, Sendable {
    /// The rotation waits: the next school day gets the position this one would have had.
    case pause
    /// The rotation carries on as if the day had happened; the position is skipped.
    case keep
}

public struct ScheduleException: Codable, Equatable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable {
        /// No school: holiday, snow day, break.
        case closed
        /// A different timetable for the day (early dismissal, assembly, exams, or a makeup day).
        case special
        /// This one day shows rotation position `position`; days after it are not affected.
        case positionOverride
    }
    public var id = UUID()
    public var start: LocalDate
    /// Inclusive.
    public var end: LocalDate
    public var name: String
    public var kind: Kind
    public var rotation: RotationEffect
    public var templateID: UUID?
    /// 0-based rotation position for `positionOverride`.
    public var position: Int?
    public var createdAt = Date()

    public init(start: LocalDate, end: LocalDate? = nil, name: String, kind: Kind, rotation: RotationEffect = .pause, templateID: UUID? = nil, position: Int? = nil) {
        self.start = start; self.end = max(end ?? start, start); self.name = name; self.kind = kind
        self.rotation = rotation; self.templateID = templateID; self.position = position
    }
    public func covers(_ date: LocalDate) -> Bool { date >= start && date <= end }
}

/// "On this date the rotation is at this position, and counts on from there."
public struct RotationAnchor: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public var date: LocalDate
    /// 0-based.
    public var position: Int
    public init(date: LocalDate, position: Int) { self.date = date; self.position = position }
}

/// A school timetable for one stretch of time (a year, semester, quarter… whatever the school uses).
public struct Timetable: Record {
    public enum Pattern: String, Codable, CaseIterable, Sendable {
        /// Days follow each other in a cycle of `rotationDays`; a cycle of one is a fixed daily schedule.
        case rotation
        /// Each weekday has its own template, optionally over a cycle of several weeks (alternating weeks).
        case weekly
    }

    public var id = UUID()
    public var name: String
    public var start: LocalDate
    public var end: LocalDate?
    /// Calendar weekdays school is normally held (1 = Sunday … 7 = Saturday).
    public var schoolWeekdays: [Int] = [2, 3, 4, 5, 6]
    public var pattern = Pattern.rotation
    public var rotationDays: [RotationDay] = []
    /// Weeks in the cycle for the weekly pattern (2 = alternating weeks).
    public var cycleWeeks = 1
    /// Template for the weekly pattern, keyed "week-weekday" with a 0-based week and the calendar weekday.
    public var weeklyTemplates: [String: UUID] = [:]
    /// The rotation at known dates; the first one is where counting starts and later ones re-anchor it.
    public var anchors: [RotationAnchor] = []
    public var templates: [DayTemplate] = []
    public var classes: [SchoolClass] = []
    public var exceptions: [ScheduleException] = []
    /// What removing a school day does unless you say otherwise.
    public var defaultClosure = RotationEffect.pause
    public var archivedAt: Date?
    public var createdAt = Date()
    public var modifiedAt = Date()

    public init(name: String, start: LocalDate, end: LocalDate? = nil) { self.name = name; self.start = start; self.end = end }

    public func template(_ id: UUID?) -> DayTemplate? { id.flatMap { id in templates.first { $0.id == id } } }
    public func schoolClass(_ id: UUID?) -> SchoolClass? { id.flatMap { id in classes.first { $0.id == id } } }
    public var rotationLength: Int { max(1, rotationDays.count) }
    public func contains(_ date: LocalDate) -> Bool { date >= start && (end.map { date <= $0 } ?? true) }
    public static func weeklyKey(week: Int, weekday: Int) -> String { "\(week)-\(weekday)" }
}
