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

/// With each of these zones, and 110 more, an ordinary formatter ended the program on Windows.
final class ZonedFormatterTests: XCTestCase {
    func testDatesInWordsInZonesWindowsCallsSomethingElse() {
        let autumn = Date(timeIntervalSince1970: 1_794_939_600), summer = Date(timeIntervalSince1970: 1_783_000_800)      // 2026-11-17 18:20 and 2026-07-02 14:00, GMT
        for (id, a, b) in [("Asia/Kolkata", "17 23:50", "2 19:30"), ("Australia/Melbourne", "18 05:20", "3 00:00"), ("America/Detroit", "17 13:20", "2 10:00"), ("America/Indiana/Knox", "17 12:20", "2 09:00"), ("Europe/Kyiv", "17 20:20", "2 17:00"),
                           ("Etc/UTC", "17 18:20", "2 14:00"), ("America/Los_Angeles", "17 10:20", "2 07:00")] {
            var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: id)!
            let f = DateFormatter.on(c); f.locale = Locale(identifier: "en_GB"); f.dateFormat = "d HH:mm"
            XCTAssertEqual(f.text(autumn, in: c.timeZone), a, id); XCTAssertEqual(f.text(summer, in: c.timeZone), b, id); XCTAssertEqual(f.text(autumn, in: c.timeZone), a, id)
        }
    }
}
