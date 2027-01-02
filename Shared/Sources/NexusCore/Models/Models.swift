import Foundation

public protocol Record: Codable, Identifiable, Equatable where ID == UUID {
    var id: UUID { get }
    var modifiedAt: Date { get set }
}

public enum Priority: Int, Codable, CaseIterable, Comparable, Sendable {
    case none = 0, low, medium, high
    public static func < (a: Priority, b: Priority) -> Bool { a.rawValue < b.rawValue }
    public var label: String { ["None", "Low", "Medium", "High"][rawValue] }
}

public enum ItemSource: String, Codable, Sendable {
    case manual, quickCapture, reminders, ical, browserExtension
    public var label: String {
        switch self {
        case .manual: return "Manual"
        case .quickCapture: return "Quick Capture"
        case .reminders: return "Apple Reminders"
        case .ical: return "Schoology iCal"
        case .browserExtension: return "Browser Extension"
        }
    }
}

public struct RecurrenceRule: Codable, Equatable, Sendable {
    public enum Frequency: String, Codable, CaseIterable, Sendable { case daily, weekdays, weekly, monthly, yearly }
    public var frequency: Frequency
    public var interval: Int
    /// For weekly repeats: the weekdays it happens on (1 = Sunday … 7 = Saturday). Nil means the start's weekday.
    public var weekdays: [Int]?
    /// The last day it can happen. Nil repeats forever. For an event this is worked out from `EventWall.until`.
    public var until: Date?
    /// The day weeks begin on (1 = Sunday, 2 = Monday). It decides which weeks "every other week" means, so it belongs to the rule and
    /// not to the device showing it.
    public var weekStart: Int?
    public init(frequency: Frequency, interval: Int = 1) {
        self.frequency = frequency
        self.interval = max(1, interval)
    }

    /// The same weekdays a number of days later (Friday and Saturday, one day on, are Saturday and Sunday).
    static func shifted(_ weekdays: [Int], by days: Int) -> [Int] { weekdays.map { (($0 - 1 + days) % 7 + 7) % 7 + 1 }.sorted() }

    public func next(after date: Date, calendar: Calendar = .current) -> Date {
        let n = max(1, interval)
        switch frequency {
        case .daily: return calendar.date(byAdding: .day, value: n, to: date)!
        case .weekly: return calendar.date(byAdding: .weekOfYear, value: n, to: date)!
        case .monthly: return calendar.date(byAdding: .month, value: n, to: date)!
        case .yearly: return calendar.date(byAdding: .year, value: n, to: date)!
        case .weekdays:
            var d = date
            repeat { d = calendar.date(byAdding: .day, value: 1, to: d)! } while calendar.isDateInWeekend(d)
            return d
        }
    }
}

/// Snapshot of a linked Apple Reminder at the last successful sync (the merge base).
public struct ReminderSnapshot: Codable, Equatable, Sendable {
    public var title: String
    public var notes: String
    public var dueDate: Date?
    public var hasTime: Bool
    public var completed: Bool
    public init(title: String, notes: String, dueDate: Date?, hasTime: Bool, completed: Bool) {
        self.title = title; self.notes = notes; self.dueDate = dueDate
        self.hasTime = hasTime; self.completed = completed
    }
}

public struct TaskItem: Record {
    public var id = UUID()
    public var title: String
    public var notes = ""
    public var dueDate: Date?
    public var hasTime = false
    public var priority = Priority.none
    public var category = ""
    public var projectID: UUID?
    public var courseID: UUID?
    public var completedAt: Date?
    public var recurrence: RecurrenceRule?
    /// The occurrence created when this recurring task was completed.
    public var spawnedID: UUID?
    public var estimatedMinutes: Int?
    /// The assignment this to-do is for ("do math homework" for Math HW). A link only: nothing is completed for you.
    public var assignmentID: UUID?
    /// When the to-do was given a block of time, where that block ends. It starts at `dueDate`.
    public var blockEnd: Date?
    public var source = ItemSource.manual
    /// The day this task was picked as a daily priority.
    public var priorityDay: Date?
    public var reminderID: String?
    public var reminderSnapshot: ReminderSnapshot?
    public var deletedAt: Date?
    public var createdAt = Date()
    public var modifiedAt = Date()

    public init(title: String, dueDate: Date? = nil, hasTime: Bool = false) {
        self.title = title; self.dueDate = dueDate; self.hasTime = hasTime
    }
    public var isCompleted: Bool { completedAt != nil }
    public func isOverdue(now: Date = Date(), calendar: Calendar = .current) -> Bool {
        // A to-do with a block of time is on time until the block is over.
        DueDate.isOverdue(blockEnd ?? dueDate, hasTime: hasTime, completed: isCompleted, now: now, calendar: calendar)
    }
}

public enum DueDate {
    /// The calendar day a deadline belongs to. A time is a moment, so it falls on the school's day (`calendar`'s zone). A date with no
    /// time is a day someone wrote down: an import's day anchor, or the day picked on this Mac. It never shifts with the zone.
    public static func day(_ due: Date, hasTime: Bool, calendar: Calendar, device: Calendar = .current) -> LocalDate {
        if hasTime { return LocalDate(due, zone: calendar.timeZone) }
        return LocalDate(due, zone: SchoolTime.isDayAnchor(due) ? TimeZone(identifier: "UTC")! : device.timeZone)
    }

    // A date without a time is stored as its day anchor (noon UTC, `SchoolTime.dayAnchor`), the same as imports, so it names
    // the same day in every zone. Values saved before that (midnight wherever the Mac was) are left as they are and read on the
    // Mac's zone: which day was meant cannot be recovered. `device` is always the Mac's calendar; only its zone is used.

    /// The stored value for a date-only deadline on `day`.
    public static func dateOnly(_ day: LocalDate) -> Date {
        SchoolTime.dayAnchor(year: day.year, month: day.month, day: day.day) ?? day.instant(minute: 12 * 60, in: TimeZone(identifier: "UTC")!)
    }

    /// The stored value for the day that was picked (or typed) on this Mac.
    public static func dateOnly(picked: Date, device: Calendar = .current) -> Date {
        dateOnly(LocalDate(picked, zone: device.timeZone))
    }

    /// The first moment of a deadline's day in `calendar`, or the moment itself when it has a time. Anything that asks a
    /// calendar which day a deadline is on must ask about this, not the stored value.
    public static func start(_ due: Date, hasTime: Bool, calendar: Calendar, device: Calendar = .current) -> Date {
        if hasTime { return due }
        return day(due, hasTime: false, calendar: calendar, device: device).instant(minute: 0, in: calendar.timeZone)
    }

    /// What a date picker on this Mac must be given to show a date-only deadline's day.
    public static func pickerDate(_ due: Date, device: Calendar = .current) -> Date {
        day(due, hasTime: false, calendar: device, device: device).instant(minute: 12 * 60, in: device.timeZone)
    }

    /// The value to store after a date picker reports `picked`. The same day again changes nothing, so opening and saving
    /// an older deadline never rewrites it.
    public static func repicked(_ current: Date, picked: Date, device: Calendar = .current) -> Date {
        let new = LocalDate(picked, zone: device.timeZone)
        return new == day(current, hasTime: false, calendar: device, device: device) ? current : dateOnly(new)
    }

    /// Adds or removes the time of a deadline, keeping its day: 5 PM on the school's clock, or the date alone.
    public static func setting(hasTime: Bool, on due: Date, hadTime: Bool, school: Calendar, device: Calendar = .current) -> Date {
        if hasTime == hadTime { return due }
        let day = day(due, hasTime: hadTime, calendar: school, device: device)
        return hasTime ? day.instant(minute: 17 * 60, in: school.timeZone) : dateOnly(day)
    }

    public static func isOverdue(_ due: Date?, hasTime: Bool, completed: Bool, now: Date, calendar: Calendar, device: Calendar = .current) -> Bool {
        guard let due, !completed else { return false }
        return hasTime ? due < now : day(due, hasTime: false, calendar: calendar, device: device) < LocalDate(now, zone: calendar.timeZone)
    }
}

public struct ResourceLink: Codable, Equatable, Hashable, Sendable {
    public var title: String
    public var url: String
    public init(title: String, url: String) { self.title = title; self.url = url }

    /// Schoology's page has a file's name twice in one link, once for screen readers with underscores ("My Notes.pdfMy_Notes.pdf"), and beside the file
    /// a second link, "VIEW", to its own viewer (seen on a real school, 2026-12-25). One file is one line with one name. Only Schoology's own attachment
    /// addresses are touched, and a link goes only when the file it shows is listed itself: nothing else on the web is second-guessed.
    public static func tidy(_ links: [ResourceLink]) -> [ResourceLink] {
        func file(_ u: String) -> String? { TextNormalize.schoologyURL(u) == nil ? nil : u.range(of: #"/attachment/\d+/"#, options: .regularExpression).map { String(u[..<$0.upperBound]) } }
        func isViewer(_ l: ResourceLink) -> Bool { URL(string: l.url)?.lastPathComponent == "docviewer" }
        let files = Set(links.filter { !isViewer($0) }.compactMap { file($0.url) })
        return links.filter { l in !(isViewer(l) && file(l.url).map(files.contains) == true) }.map { ResourceLink(title: String((file($0.url) == nil ? $0.title : once($0.title)).prefix(200)), url: $0.url) }
    }
    private static func once(_ t: String) -> String {
        guard t.count.isMultiple(of: 2), t.contains(".") else { return t }
        let half = t.index(t.startIndex, offsetBy: t.count / 2), a = String(t[..<half]), b = String(t[half...])
        guard a.range(of: #"\.(?=[A-Za-z0-9]*[A-Za-z])[A-Za-z0-9]{1,5}$"#, options: .regularExpression) != nil else { return t }
        func plain(_ x: String) -> String { String(x.map { $0.isLetter || $0.isNumber || $0 == "." ? $0 : "_" }) }
        return plain(a) == plain(b) ? a : t
    }
}

public enum SyncSource: String, Codable, CaseIterable, Sendable {
    case ical, browserExtension
    public var label: String { self == .ical ? "iCal feed" : "Browser extension" }
}

public enum AssignmentField: String, Codable, CaseIterable, Sendable {
    case title, courseName, details, dueDate, url, resources
    public var label: String {
        switch self {
        case .title: return "Title"
        case .courseName: return "Course"
        case .details: return "Description"
        case .dueDate: return "Due date"
        case .url: return "Link"
        case .resources: return "Resources"
        }
    }
}

public struct DueValue: Codable, Equatable, Sendable {
    public var date: Date
    public var hasTime: Bool
    public init(date: Date, hasTime: Bool) { self.date = date; self.hasTime = hasTime }
}

/// What Schoology says about your own hand-in. Separate from whether you consider the work done.
public enum SubmissionStatus: String, Codable, Sendable {
    case missing, submitted, late
    public var label: String {
        switch self {
        case .missing: return "Not handed in"
        case .submitted: return "Handed in"
        case .late: return "Handed in late"
        }
    }
    public var handedIn: Bool { self != .missing }
}

/// A score read by another of the student's devices, and which one.
public struct SharedScore: Codable, Equatable, Sendable {
    public var grade: String, at: Date, from: String
    public init(grade: String, at: Date, from: String) { self.grade = grade; self.at = at; self.from = from }
}

/// Details only Schoology's own pages carry. A missing value means "not known", never "none".
public struct SchoologyInfo: Codable, Equatable, Sendable {
    /// "assignment", "assessment" or "discussion", as listed in the course materials.
    public var kind: String?
    /// The school's site, since ids from different schools mean different things.
    public var host: String?
    public var courseID: String?
    public var folder: [String]?
    public var category: String?
    public var period: String?
    /// The score this device read from Schoology itself. Another device's never goes here; screens show `score`.
    public var grade: String?
    /// When this device last read `grade`.
    public var gradeAt: Date?
    /// A score another of the student's devices shares: shown, never passed on, gone when that device takes it back.
    public var shared: SharedScore?
    public var submission: SubmissionStatus?
    /// Schoology's grade report marks it Missing. False once a later report no longer does; nil when no report was read.
    public var reportedMissing: Bool?
    /// The grade report has it graded, excused or waiting for a grade. The fact alone, never the score.
    public var reportedSettled: Bool?
    /// When the assignment's own page was last read.
    public var checkedAt: Date?
    public init() {}

    /// The score to show: whichever of the student's devices read it last.
    public var score: String? {
        guard let shared else { return grade }
        return grade != nil && (gradeAt ?? .distantPast) >= shared.at ? grade : shared.grade
    }

    /// Beside work: what is known of the hand-in. An empty drop box says nothing once the work has a grade: it was handed in on paper, or in class.
    public var handInWords: String? {
        guard submission?.handedIn != true, !(score ?? "").isEmpty || reportedSettled == true else { return submission?.label }
        return (score ?? "").isEmpty ? "In the grade report" : nil
    }

    mutating func merge(_ new: SchoologyInfo) {
        kind = new.kind ?? kind
        host = new.host ?? host
        courseID = new.courseID ?? courseID
        folder = new.folder ?? folder
        category = new.category ?? category
        period = new.period ?? period
        if new.grade != nil { grade = new.grade; gradeAt = new.gradeAt }
        submission = new.submission ?? submission
        reportedMissing = new.reportedMissing ?? reportedMissing
        reportedSettled = new.reportedSettled ?? reportedSettled
        checkedAt = new.checkedAt ?? checkedAt
    }
}

/// What one source last told us about an assignment.
public struct SourceState: Codable, Equatable, Sendable {
    public var title: String?
    public var courseName: String?
    public var details: String?
    public var due: DueValue?
    public var url: String?
    public var resources: [ResourceLink] = []
    public var firstSeen: Date
    public var lastVerified: Date
    /// Set only when this source *changed* its due date after first reporting it.
    public var dueChangedAt: Date?
    /// The deadline as written in school-local time, independent of any time-zone setting.
    public var wall: String?
    /// True when `due` came from a real timestamp.
    public var exact: Bool?
    /// The deadline exactly as Schoology displayed it.
    public var dueText: String?
    /// Schoology listed it as overdue the last time this source saw it, so it is still to be done.
    public var outstanding: Bool?
    /// True once `details` is the whole description rather than a list's preview of it.
    public var detailsComplete: Bool?
    /// When a complete page was read and showed this field ("details", "resources") to be empty.
    /// Provenance for a removal: without it, a missing value only ever means "not retrieved".
    public var absentAt: [String: Date]?
    public init(firstSeen: Date) { self.firstSeen = firstSeen; self.lastVerified = firstSeen }
}

public struct FieldConflict: Codable, Equatable, Identifiable, Sendable {
    public var field: AssignmentField
    /// Human readable competing values, keyed by source (or "you").
    public var values: [String: String]
    public var detectedAt: Date
    public var id: String { field.rawValue }
    public init(field: AssignmentField, values: [String: String], detectedAt: Date) {
        self.field = field; self.values = values; self.detectedAt = detectedAt
    }
}

public enum CompletionOrigin: String, Codable, Sendable { case you, bulk, imported }

public struct Assignment: Record {
    public var id = UUID()
    public var title: String
    public var courseID: UUID?
    public var courseName = ""
    public var details = ""
    public var dueDate: Date?
    public var hasTime = false
    public var url: String?
    public var resources: [ResourceLink] = []
    public var notes = ""
    public var priority = Priority.none
    public var estimatedMinutes: Int?
    public var completedAt: Date?
    /// How it came to be completed. Only work you ticked off yourself counts as done "today";
    /// bulk clean-ups and imports record when, but are not activity.
    public var completionOrigin: CompletionOrigin?
    /// Set on work that was already long past when first imported. It is neither completed nor overdue.
    public var archivedAt: Date?
    public var priorityDay: Date?
    /// The person said this is current work, so age never files it away again.
    public var keptOpen: Bool?
    public var school: SchoologyInfo?
    /// Your own answer to "is this a major assessment?"; nil follows the category.
    public var assessmentOverride: Bool?
    /// When a sync last changed something about work already recorded.
    public var updatedBySyncAt: Date?
    public var origin = ItemSource.manual

    public var schoologyID: String?
    public var icalUID: String?
    public var sources: [String: SourceState] = [:]
    /// Fields the user edited by hand; imports never overwrite them.
    public var lockedFields: Set<AssignmentField> = []
    public var conflicts: [FieldConflict] = []
    /// Conflicts the user already decided, so they are not raised again.
    public var dismissedConflicts: [String: [String: String]] = [:]
    public var lastSyncedAt: Date?
    public var missingFromFeed = false
    public var deletedAt: Date?
    public var createdAt = Date()
    public var modifiedAt = Date()

    public init(title: String, dueDate: Date? = nil, hasTime: Bool = false) {
        self.title = title; self.dueDate = dueDate; self.hasTime = hasTime
    }
    public var isCompleted: Bool { completedAt != nil }
    public var isArchived: Bool { archivedAt != nil && completedAt == nil }
    /// Still something to do: not finished and not merely historical.
    public var isOpen: Bool { completedAt == nil && archivedAt == nil }
    /// Past due and not done, by the rule both products share (`Contracts/status-vectors.json`). Work from Schoology is overdue only
    /// with evidence: its grade report says Missing, Schoology listed it as overdue, or an empty drop box was seen at or after the
    /// deadline. Evidence does not grow old: it stands until something says otherwise (a hand-in, a grade, a later deadline, your tick). A passed deadline
    /// with neither is `isUnverifiedPast`. Handed-in or graded work is not late, but stays open until you tick it: nothing here
    /// marks work done. Your own work and calendar-feed work is overdue when it is past due and open.
    public func isOverdue(now: Date = Date(), calendar: Calendar = .current) -> Bool {
        if isReportedMissing { return isOpen }
        guard DueDate.isOverdue(dueDate, hasTime: hasTime, completed: !isOpen, now: now, calendar: calendar) else { return false }
        if isSettledBySchool { return false }
        return !isUnverifiedPast
    }
    /// Schoology shows a grade for it, or says it was handed in: it is not late, whether or not you have ticked it yet.
    public var isSettledBySchool: Bool {
        if isReportedMissing { return false }
        if let g = school?.score, !g.trimmingCharacters(in: .whitespaces).isEmpty { return true }
        if let sub = school?.submission, sub.handedIn { return true }
        return school?.reportedSettled == true
    }
    /// Schoology's own word for it, in the grade report. It counts with any deadline and with none, and more than a zero entered for it.
    public var isReportedMissing: Bool { school?.reportedMissing == true }
    /// Work from Schoology whose deadline has passed with nothing saying it is late: Schoology did not list it as overdue, and no
    /// empty drop box was seen at or after the deadline. Its state is unknown, so it is not called overdue.
    public var isUnverifiedPast: Bool {
        guard let ext = source(.browserExtension), school != nil, let due = dueDate, !isReportedMissing else { return false }
        if ext.outstanding == true { return false }
        if school?.submission == .missing, let seen = school?.checkedAt, seen >= due { return false }
        return true
    }
    /// Where it stands, in one word that every list and count uses. `unknown`: the deadline has passed and nothing says whether it was handed in.
    public enum Standing: Equatable, Sendable { case done, settled, missing, overdue, unknown, open }
    public func standing(now: Date, calendar: Calendar) -> Standing {
        if !isOpen { return .done }
        if isReportedMissing { return .missing }
        if isSettledBySchool { return .settled }
        if isOverdue(now: now, calendar: calendar) { return .overdue }
        return DueDate.isOverdue(dueDate, hasTime: hasTime, completed: false, now: now, calendar: calendar) ? .unknown : .open
    }
    /// The heading over late work, the same in every product: Schoology's "Missing" is stronger than a deadline that has passed.
    public static func lateTitle(missing: Int, overdue: Int) -> String { missing == 0 ? "Overdue" : overdue == 0 ? "Missing" : "Missing or overdue" }
    /// Handed in according to Schoology but not yet marked done here.
    public var awaitingYourTick: Bool { isOpen && school?.submission?.handedIn == true }
    public var isAssessment: Bool {
        if let assessmentOverride { return assessmentOverride }
        if school?.kind == "assessment" { return true }
        // Schools name their categories differently, so look for the usual words.
        let category = school?.category?.lowercased() ?? ""
        // A category that lumps homework in with quizzes says nothing about this one item.
        if ["homework", "assignments", "classwork", "class work"].contains(where: category.contains) { return false }
        return ["assessment", "test", "quiz", "exam"].contains { category.contains($0) }
    }
    /// True while only a list's preview of the description has been read.
    public var hasPreviewOnly: Bool {
        guard let state = source(.browserExtension), state.detailsComplete != true else { return false }
        return state.details != nil && state.details == details
    }
    public func source(_ s: SyncSource) -> SourceState? { sources[s.rawValue] }
}

public struct Course: Record {
    public var id = UUID()
    public var name: String
    public var colorHex: String
    public var aliases: [String] = []
    public var archived = false
    /// The Schoology section ids this course has been seen under.
    public var schoologyIDs: [String]?
    /// The same, newest first. A class that goes on under a new number in the second semester is the later section now; Schoology's numbers only rise.
    public var sections: [String] { (schoologyIDs ?? []).sorted { $0.count != $1.count ? $0.count > $1.count : $0 > $1 } }
    public var lastScannedAt: Date?
    public var scanComplete: Bool?
    public var scanWarnings: [String]?
    /// The course's own look, shared with the extension (sync protocol 3). All optional: older data has none.
    public var nickname: String?
    public var icon: String?
    public var pinned: Bool?
    public var hidden: Bool?
    public var order: Int?
    /// `lib:<id>`, an `https://` address, or `asset:<24 hex>` (a picture kept in the asset store).
    public var cover: String?
    public var coverStyle: JSONValue?
    public var coverHeight: Double?
    /// A copy of a library or web cover that Desk can show, `asset:<24 hex>`, made by the extension. Desk never writes it.
    public var coverArt: String?
    public var createdAt = Date()
    public var modifiedAt = Date()
    public init(name: String, colorHex: String) { self.name = name; self.colorHex = colorHex }
}

public struct Milestone: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public var title: String
    public var dueDate: Date?
    public var completedAt: Date?
    public init(title: String, dueDate: Date? = nil) { self.title = title; self.dueDate = dueDate }
}

public struct Project: Record {
    public var id = UUID()
    public var name: String
    public var details = ""
    public var icon = "folder.fill"
    public var colorHex = Palette.colors[0]
    public var deadline: Date?
    public var notes = ""
    public var milestones: [Milestone] = []
    public var archived = false
    public var createdAt = Date()
    public var modifiedAt = Date()
    public init(name: String) { self.name = name }
}

public enum EventCategory: String, Codable, CaseIterable, Sendable {
    case personal, school, work, activity, appointment, other
    /// A category this version does not know (written by a later one) reads as Other rather than losing the event.
    public init(from decoder: Decoder) throws {
        self = EventCategory(rawValue: (try? decoder.singleValueContainer().decode(String.self)) ?? "") ?? .other
    }
    public var label: String { self == .activity ? "Sports and activities" : rawValue.capitalized }
    public var colorHex: String {
        switch self {
        case .personal: return "#2E9E83"
        case .school: return "#5B5BD6"
        case .work: return "#D9822B"
        case .activity: return "#C2548B"
        case .appointment: return "#3B8EDC"
        case .other: return "#8B8D98"
        }
    }
}

/// Events owned by Nexus Desk: created by hand, or mirrored from the iCal feed.
/// Apple Calendar events are read live from EventKit and never stored here.
public struct EventItem: Record {
    public var id = UUID()
    public var title: String
    /// The times as written, for everything that is not an exact moment (see EventClock.swift). `start`, `end`, `skipped` and the
    /// rule's `until` are worked out from it.
    public var wall: EventWall?
    public var start: Date
    public var end: Date
    public var allDay = false
    public var notes = ""
    public var location = ""
    public var url: String?
    public var category = EventCategory.personal
    public var source = ItemSource.manual
    public var externalKey: String?
    public var recurrence: RecurrenceRule?
    public var missingFromFeed = false
    /// Starts of occurrences removed from a repeating event ("delete this one").
    public var skipped: [Date]?
    public var deletedAt: Date?
    public var createdAt = Date()
    public var modifiedAt = Date()
    public init(title: String, start: Date, end: Date, allDay: Bool = false) {
        self.title = title; self.start = start; self.end = end; self.allDay = allDay
    }
}

public struct Note: Record {
    public var id = UUID()
    public var title: String
    public var body = ""
    public var projectID: UUID?
    public var createdAt = Date()
    public var modifiedAt = Date()
    public init(title: String) { self.title = title }
}

public struct SyncRun: Record {
    public enum Status: String, Codable, Sendable { case success, partial, failed }
    public var id = UUID()
    public var date: Date
    public var source: SyncSource
    public var status: Status
    public var added = 0
    public var updated = 0
    public var unchanged = 0
    public var removed = 0
    public var conflicts = 0
    public var message = ""
    public var modifiedAt = Date()
    public init(date: Date, source: SyncSource, status: Status, message: String = "") {
        self.date = date; self.source = source; self.status = status; self.message = message
    }
}

/// What automatic backups are encrypted with. The private key is stored only locked by the password,
/// so backups can be made without asking for it, and opening one needs it. Nothing goes in the keychain.
public struct BackupProtection: Codable, Equatable, Sendable {
    public var publicKey: Data
    public var salt: Data
    public var iterations: Int
    public var lockedPrivateKey: Data
}

public struct CourseSections: Codable, Hashable, Sendable {
    /// Shown beside Materials and Grades, in this order.
    public var pinned: [String] = []
    /// The order of what is under More. A section not named here follows as the school has it.
    public var order: [String] = []
    public init(pinned: [String] = [], order: [String] = []) { self.pinned = pinned; self.order = order }
    public func isPinned(_ k: String) -> Bool { pinned.contains(k) }
    public mutating func pin(_ k: String, _ on: Bool) { pinned.removeAll { $0 == k }; if on { pinned.append(k) } }
    /// Sorted for the menu; stable for the ones nobody moved.
    public func sorted(_ keys: [String]) -> [String] { let at = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a }); return keys.enumerated().sorted { (at[$0.element] ?? order.count, $0.offset) < (at[$1.element] ?? order.count, $1.offset) }.map(\.element) }
    /// Put in this order by hand. Sections of other courses keep their place in what is remembered.
    public mutating func arrange(_ keys: [String]) { pinned = keys.filter(pinned.contains) + pinned.filter { !keys.contains($0) }; order = keys + order.filter { !keys.contains($0) } }
}

/// A file, link, page or folder of a course, kept at hand by the student.
public struct Bookmark: Codable, Hashable, Identifiable, Sendable {
    public static let limit = 600
    public var id: String, title: String, url: String, kind: String, courseID: UUID?
    /// The course's number at the school, and the folder's, where it is one.
    public var school: String, folder: String?, color: String?, path: [String], addedAt: Date
    public init(id: String, title: String, url: String, kind: String, courseID: UUID?, school: String, folder: String?, color: String?, path: [String], addedAt: Date) {
        self.id = id; self.title = title; self.url = url; self.kind = kind; self.courseID = courseID; self.school = school; self.folder = folder; self.color = color; self.path = path; self.addedAt = addedAt
    }
    /// The same thing is one bookmark, wherever it was found.
    public static func id(_ url: String, folder: String?, school: String) -> String { folder.map { "folder/\(school)/\($0)" } ?? url }
}

public struct Preferences: Record {
    public static let fixedID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    public var id = Preferences.fixedID
    public var onboardingDone = false
    public var icalRefreshMinutes = 30
    /// IANA identifier of the school's time zone, e.g. "America/Los_Angeles".
    public var schoolTimeZone: String?
    /// The zone is only where this device was, because nothing better was known. Any device that knows better corrects it.
    public var schoolTimeZoneGuessed: Bool?
    /// How the student arranged the sections of a course, the same in every course. Materials and Grades always come first.
    public var courseSections: CourseSections?
    /// Course materials kept at hand, newest first.
    public var bookmarks: [Bookmark]?
    /// Breaks the student was asked about and said no to, such as "Winter break 2026". Nil until then.
    public var breaksRefused: [String]?
    /// When the zone was chosen, so the last choice made on any of the student's devices counts.
    public var schoolTimeZoneAt: Date?
    public var selectedCalendarIDs: [String] = []
    public var remindersListIDs: [String] = []
    /// Reminders list that receives tasks created in Nexus Desk; nil = don't export.
    public var remindersExportListID: String?
    public var notificationsEnabled = false
    public var notifyAssignments = true
    public var notifyTasks = true
    public var notifyEvents = true
    public var notifyMilestones = true
    public var leadHours = 24
    public var eventLeadMinutes = 15
    public var morningHour = 8
    public var quickCaptureEnabled = true
    public var backupProtection: BackupProtection?
    /// Mark work done when Schoology first shows it as handed in. Off unless chosen.
    public var completeWhenSubmitted: Bool?
    /// Feed item keys the user reclassified: true = assignment, false = plain event.
    public var feedOverrides: [String: Bool] = [:]
    /// When you can work. Nil until chosen; planning then uses `WeeklyAvailability.standard` and says so.
    public var availability: WeeklyAvailability?
    /// Show your own time estimates in lists. Off by default; estimates live in an item's details.
    public var showEstimates: Bool?
    /// Calendar categories you chose to hide (see `CalendarCategory`). Nothing is hidden by default.
    public var hiddenCalendarCategories: [String]?
    /// Courses you chose to hide from Calendar and Schedule: their classes, assignments and tasks. Theirs elsewhere are unaffected.
    public var hiddenCalendarCourses: [UUID]?
    /// The active theme, tweaks and accent, shared with the extension while linked (nil: never chosen).
    public var look: LookState?
    /// This device looks its own way: its theme, or its courses' pictures, neither follow the other devices nor are followed. About this device, never shared.
    public var themeApart: Bool?
    public var artApart: Bool?
    /// Your own pictures, kept until you delete them, whether or not a course shows them.
    public var pictures: [OwnPicture]?
    /// The icon of Nexus Desk, on this Mac. Nil: the one it comes with.
    public var deskIcon: DeskIcon?
    /// The icon goes along when the theme changes.
    public var deskIconMatches: Bool?
    /// Dashboard sections in the order you chose, and the ones you hid. Nil means the standard layout.
    public var dashboardOrder: [String]?
    public var dashboardHidden: [String]?
    public var dashboardOneColumn: Bool?
    /// Today's parts in the student's order on a phone, a tablet and in Windows (`HomeBlock`), and how the week's progress is drawn (`ProgressLook`).
    public var homeBlocks: [String]?
    public var progressKind: String?
    /// Tell me when a class is about to start. Off unless chosen.
    public var notifyClasses: Bool?
    public var classLeadMinutes: Int?
    /// A second warning before a deadline, in hours. Nil: one is enough.
    public var secondLeadHours: Int?
    /// Minutes after midnight between which reminders wait, on the clock where the student is. Both or neither.
    public var quietFrom: Int?
    public var quietUntil: Int?
    /// Give reminders here as well when an iPhone gives them already. Only asked on a Mac.
    public var remindsBesidePhone: Bool?
    /// What the menu bar item shows beside its icon: "none", "class", "deadline", "rotation".
    public var menuBarTitle: String?
    /// The school-day label (Day 2) is shown beside dates.
    public var showRotationDay: Bool?
    /// How each course counts toward a GPA, by the course's id. Set on the phone.
    public var gpa: [String: GPACourse]?
    /// The school's own calendar, when days were taken from one.
    public var schoolCalendar: SchoolCalendarLink?
    public var modifiedAt = Date()
    public init() {}
}
/// Where the school publishes its calendar and which days came from it, so reading it again replaces those and nothing else.
public struct SchoolCalendarLink: Codable, Equatable, Sendable {
    public var url: String?, made: [UUID], at: Date
    public init(url: String?, made: [UUID], at: Date) { self.url = url; self.made = made; self.at = at }
}
/// Which kind of course it is ("regular", "honors", "ap"), its credits, and whether it counts. The sums are the extension's own (gpa.js).
public struct GPACourse: Codable, Equatable, Sendable {
    public var level: String?, credits: Double?, leftOut: Bool?
    public init(level: String? = nil, credits: Double? = nil, leftOut: Bool? = nil) { self.level = level; self.credits = credits; self.leftOut = leftOut }
}

public enum Palette {
    public static let colors = ["#5B5BD6", "#2E9E83", "#D9822B", "#D6409F", "#0090FF", "#E5484D", "#8E4EC6", "#46A758"]
    public static func color(for text: String) -> String {
        let sum = text.lowercased().unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFFFF }
        return colors[sum % colors.count]
    }
}

/// The active appearance, as chosen in either product. Layout choices of a window are not part of it.
public struct LookState: Codable, Equatable, Sendable {
    public var theme: String?
    public var accent: String?
    public var density: String?
    public var fontScale: Double?
    public var tweaks: [String: JSONValue] = [:]
    /// A checked copy (`asset:<id>`) of the picture behind the pages, shared by the extension, so Desk can draw it.
    public var backgroundArt: String?
    /// Artwork you starred, by its library id, and themes as `theme:<id>`. The same list on every device.
    public var starred: [String]?
    public init() {}
}

/// A picture the person added, by the content id it is stored under.
public struct OwnPicture: Codable, Equatable, Hashable, Sendable, Identifiable {
    public var id: String, name: String, at: Date
    public init(id: String, name: String, at: Date = Date()) { self.id = id; self.name = name; self.at = at }
}

/// A named theme the person saved. The theme itself is the shared theme format (`nexus-theme`) kept as it arrived, so a
/// preset made in one product round-trips through the other unchanged. Deleting sets `deletedAt`; nothing is hard-deleted.
public struct ThemePreset: Record {
    public var id = UUID()
    public var presetID: String
    public var name: String
    public var theme: JSONValue
    public var deletedAt: Date?
    public var modifiedAt = Date()
    public init(presetID: String, name: String, theme: JSONValue) { self.presetID = presetID; self.name = name; self.theme = theme }
}

public struct AppData: Codable, Equatable {
    public var tasks: [TaskItem] = []
    public var assignments: [Assignment] = []
    public var projects: [Project] = []
    public var courses: [Course] = []
    public var events: [EventItem] = []
    public var notes: [Note] = []
    public var syncRuns: [SyncRun] = []
    public var workSessions: [WorkSession] = []
    public var timetables: [Timetable] = []
    public var preferences = Preferences()
    public var sharedValues: [SharedValue] = []
    public var presets: [ThemePreset] = []
    public var syncLink: SyncLink?
    public init() {}

    /// A backup made before a kind of record existed simply has none of it.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func list<T: Decodable>(_ key: CodingKeys) throws -> [T] { try c.decodeIfPresent([T].self, forKey: key) ?? [] }
        tasks = try list(.tasks)
        assignments = try list(.assignments)
        projects = try list(.projects)
        courses = try list(.courses)
        events = try list(.events)
        notes = try list(.notes)
        syncRuns = try list(.syncRuns)
        workSessions = try list(.workSessions)
        timetables = try list(.timetables)
        preferences = try c.decodeIfPresent(Preferences.self, forKey: .preferences) ?? Preferences()
        sharedValues = try list(.sharedValues)
        presets = try list(.presets)
        syncLink = try c.decodeIfPresent(SyncLink.self, forKey: .syncLink)
    }
}
