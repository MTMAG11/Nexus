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
    /// The period this slot is for ("1", "B"…). The class comes from the timetable's period list unless `classID` overrides it.
    public var period: String?
    /// A reusable custom entry (Community Time, Assembly…). Its name, colour and place come from the activity.
    public var activityID: UUID?
    public init(label: String, kind: BlockKind = .classPeriod, classID: UUID? = nil, startMinute: Int, endMinute: Int) {
        self.label = label; self.kind = kind; self.classID = classID; self.startMinute = startMinute; self.endMinute = endMinute
    }
    public var minutes: Int { endMinute - startMinute }
}

/// A period of the school day and the class you have in it. One place to say "period 1 is Math".
public struct PeriodDef: Codable, Equatable, Identifiable, Sendable {
    /// What the schedule calls it: "1", "A", "Block 3". Unique within a timetable.
    public var label: String
    /// A longer name if the label alone is not enough.
    public var name: String?
    public var classID: UUID?
    public var id: String { label }
    public init(label: String, name: String? = nil, classID: UUID? = nil) { self.label = label; self.name = name; self.classID = classID }
    public var displayName: String {
        if let name, !name.isEmpty { return name }
        // "1" and "B" read as "Period 1" and "Period B"; anything longer is already a name.
        return label.count <= 2 ? "Period \(label)" : label
    }
}

/// A reusable entry that is not a class: Community Time, Lunch, Assembly…
public struct TimetableActivity: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public var name: String
    public var kind: BlockKind
    public var colorHex: String?
    public var defaultMinutes: Int?
    public var location: String?
    public var notes: String?
    public init(name: String, kind: BlockKind = .other, colorHex: String? = nil, defaultMinutes: Int? = nil, location: String? = nil, notes: String? = nil) {
        self.name = name; self.kind = kind; self.colorHex = colorHex; self.defaultMinutes = defaultMinutes; self.location = location; self.notes = notes
    }
}

/// The shape of a day (its bell schedule and what is in each slot). Rotation days and special schedules use one each.
public struct DayTemplate: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public var name: String
    public var blocks: [TimetableBlock] = []
    /// A saved special schedule, kept for reuse rather than belonging to a rotation day.
    public var special: Bool?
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
    // Stored optionally so timetables saved by older versions still read.
    var periodsStored: [PeriodDef]?
    var activitiesStored: [TimetableActivity]?
    // Academic structure (all optional, so timetables saved before it existed read unchanged).
    /// The academic period this one sits inside (a semester inside a year, a quarter inside a semester).
    public var parentID: UUID?
    /// What the school calls it: "Semester", "Quarter", "Trimester"… Only a label.
    public var periodKind: String?
    /// True when this period takes its schedule, periods and classes from its parent and stores only what it changes.
    public var inherits: Bool?
    /// True when an inheriting period uses its own school days and rotation instead of its parent's.
    public var ownDays: Bool?
    /// True when the rotation starts again at the first day at this period's start. Otherwise it carries on.
    public var restartRotation: Bool?
    /// Things the parent has that this period does not want (ids), and parent periods it removes (labels).
    public var removedIDs: [UUID]?
    public var removedPeriods: [String]?
    /// Set only on a resolved copy: where week parity counts from, so an inherited alternating-week cycle carries on.
    var cycleReference: LocalDate?
    /// The periods of the day and the class for each. Entries that name a period show its class.
    public var periods: [PeriodDef] {
        get { periodsStored ?? [] }
        set { periodsStored = newValue.isEmpty ? nil : newValue }
    }
    /// Custom entries you can drop into any day.
    public var activities: [TimetableActivity] {
        get { activitiesStored ?? [] }
        set { activitiesStored = newValue.isEmpty ? nil : newValue }
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, start, end, schoolWeekdays, pattern, rotationDays, cycleWeeks, weeklyTemplates, anchors, templates, classes
        case exceptions, defaultClosure, archivedAt, createdAt, modifiedAt
        case periodsStored = "periods", activitiesStored = "activities"
        case parentID, periodKind, inherits, ownDays, restartRotation, removedIDs, removedPeriods
    }

    public init(name: String, start: LocalDate, end: LocalDate? = nil) { self.name = name; self.start = start; self.end = end }

    public func template(_ id: UUID?) -> DayTemplate? { id.flatMap { id in templates.first { $0.id == id } } }
    public func period(_ label: String?) -> PeriodDef? { label.flatMap { l in periods.first { $0.label.caseInsensitiveCompare(l) == .orderedSame } } }
    public func activity(_ id: UUID?) -> TimetableActivity? { id.flatMap { id in activities.first { $0.id == id } } }
    public func schoolClass(_ id: UUID?) -> SchoolClass? { id.flatMap { id in classes.first { $0.id == id } } }
    public var rotationLength: Int { max(1, rotationDays.count) }
    /// The entry of the same day that shares time with this one.
    public func clash(_ b: TimetableBlock, in day: [TimetableBlock]) -> TimetableBlock? { day.first { $0.id != b.id && $0.startMinute < b.endMinute && b.startMinute < $0.endMinute } }
    /// What an entry is called: its class, or its period's, or itself.
    public func title(_ b: TimetableBlock) -> String { schoolClass(b.classID ?? period(b.period)?.classID)?.name ?? b.label }
    /// The course that meets in a period, on every day that has it. A class that already stands for the course is used again.
    public mutating func assign(_ course: Course?, to label: String) {
        guard let i = periods.firstIndex(where: { $0.label == label }) else { return }
        guard let course else { periods[i].classID = nil; return }
        if let c = classes.first(where: { $0.courseID == course.id }) { periods[i].classID = c.id; return }
        var c = SchoolClass(name: course.nickname ?? course.name, colorHex: course.colorHex); c.courseID = course.id; classes.append(c); periods[i].classID = c.id
    }
    public func contains(_ date: LocalDate) -> Bool { date >= start && (end.map { date <= $0 } ?? true) }
    public static func weeklyKey(week: Int, weekday: Int) -> String { "\(week)-\(weekday)" }
}
