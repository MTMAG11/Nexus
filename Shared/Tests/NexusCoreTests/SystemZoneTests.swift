import XCTest
@testable import NexusCore

/// On Windows the ordinary way to set a zone ended the program.
final class SystemZoneTests: XCTestCase {
    func testTheZoneOfTheProgramCanBeChangedAndCalendarsAndFileNamesFollow() {
        let was = SystemZone.current; defer { SystemZone.current = was }
        let then = Date(timeIntervalSince1970: 1_794_939_600)      // 2026-11-17, 18:20 in London
        for (id, hour) in [("Europe/London", 18), ("America/Los_Angeles", 10), ("Asia/Kolkata", 23), ("Pacific/Auckland", 7), ("America/Los_Angeles", 10)] {
            SystemZone.current = TimeZone(identifier: id)!
            XCTAssertEqual(SystemZone.current.identifier, id); XCTAssertEqual(Calendar.current.component(.hour, from: then), hour, id)
            XCTAssertEqual(Backup.stamp(then), id == "Pacific/Auckland" ? "2026-11-18-072000" : String(format: "2026-11-17-%02d%02d00", hour, id.hasPrefix("Asia") ? 50 : 20), id)
        }
    }
}

/// Reminders, the plan and the list of changes write dates in the program's zone while no school zone is known. A class of its own each, so on Windows, where a formatter once ended the program, it is plain which one did.
final class CalendarZoneFormatterTests: XCTestCase {
    func testAFormatterTakesTheZoneOfTheCalendar() {
        let was = SystemZone.current; defer { SystemZone.current = was }
        SystemZone.current = TimeZone(identifier: "Asia/Kolkata")!
        let f = DateFormatter(); f.calendar = Calendar.current; f.timeZone = Calendar.current.timeZone; f.locale = Locale(identifier: "en_GB"); f.dateFormat = "HH:mm"
        XCTAssertEqual(f.string(from: Date(timeIntervalSince1970: 1_794_939_600)), "23:50")
    }
}
final class NamedZoneFormatterTests: XCTestCase {
    func testAFormatterTakesAZoneByItsName() {
        let was = SystemZone.current; defer { SystemZone.current = was }
        SystemZone.current = TimeZone(identifier: "Asia/Kolkata")!
        let f = DateFormatter(); f.timeZone = TimeZone(identifier: SystemZone.current.identifier); f.locale = Locale(identifier: "en_GB"); f.dateFormat = "HH:mm"
        XCTAssertEqual(f.string(from: Date(timeIntervalSince1970: 1_794_939_600)), "23:50")
    }
}
