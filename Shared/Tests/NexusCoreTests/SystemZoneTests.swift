import XCTest
@testable import NexusCore

/// On Windows the ordinary way to set a zone ended the program.
final class SystemZoneTests: XCTestCase {
    func testTheZoneOfTheProgramCanBeChangedAndEverythingFollows() {
        let was = SystemZone.current; defer { SystemZone.current = was }
        let then = Date(timeIntervalSince1970: 1_794_939_600)      // 2026-11-17, 18:20 in London
        for (id, hour) in [("Europe/London", 18), ("America/Los_Angeles", 10), ("Asia/Kolkata", 23), ("Pacific/Auckland", 7), ("America/Los_Angeles", 10)] {
            SystemZone.current = TimeZone(identifier: id)!
            XCTAssertEqual(SystemZone.current.identifier, id); XCTAssertEqual(Calendar.current.component(.hour, from: then), hour, id)
            XCTAssertEqual(Backup.stamp(then, "HH"), String(format: "%02d", hour), id)
            let f = DateFormatter(); f.timeZone = SystemZone.current; f.locale = Locale(identifier: "en_GB"); f.dateFormat = "HH:mm"; XCTAssertEqual(f.string(from: then), String(format: "%02d:%02d", hour, id.hasPrefix("Asia") ? 50 : 20), id)
        }
    }
}
