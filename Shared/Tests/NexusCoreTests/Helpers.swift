import XCTest
@testable import NexusCore

enum T {
    static var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        c.locale = Locale(identifier: "en_US_POSIX")
        return c
    }()
    /// December 2026. The 14th is a Monday.
    static func day(_ d: Int, _ h: Int = 0, _ m: Int = 0, month: Int = 12, year: Int = 2026) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: d, hour: h, minute: m))!
    }
    /// A date-only deadline as it is stored.
    static func allDay(_ d: Int, month: Int = 12, year: Int = 2026) -> Date { DueDate.dateOnly(LocalDate(year: year, month: month, day: d)) }
    static func due(_ d: Int, _ h: Int? = nil) -> DueValue { DueValue(date: day(d, h ?? 0), hasTime: h != nil) }

    static func temporaryDirectory() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("nexus-tests-\(UUID().uuidString)")
        try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

extension AppData {
    mutating func sync(_ items: [ImportedAssignment], at now: Date) {
        var r = Reconciler(now: now, calendar: T.calendar)
        for item in items { r.apply(item, to: &self) }
    }
}
