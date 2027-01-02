import XCTest
import EventKit
import NexusCore
import NexusArt
@testable import NexusMobile

/// Schoolwork in a real Apple calendar of the simulator: in, moved, taken out by hand, and out again, with the student's own event in the same calendar. `sim-test.sh` and GitHub allow it beforehand (`scripts/sim-calendar.sh`). The test itself never asks: the question would wait for ever where nobody can answer it.
@MainActor final class AppleShelfTests: XCTestCase {
    func testSchoolworkInAppleCalendar() async throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Only in the simulator's own calendar.")
        #else
        let store = EKEventStore(); guard AppleShelf.isAllowed else { if ProcessInfo.processInfo.environment["NEXUS_CALENDAR"] == "1" { return XCTFail("The calendar should have been allowed.") }; throw XCTSkip("Run scripts/sim-calendar.sh first.") }
        let c = EKCalendar(for: .event, eventStore: store); c.title = "Nexus test"; c.source = try XCTUnwrap(store.defaultCalendarForNewEvents?.source ?? store.sources.first { $0.sourceType == .local }); try store.saveCalendar(c, commit: true); defer { try? store.removeCalendar(c, commit: true) }
        let now = Date(), own = EKEvent(eventStore: store); own.calendar = c; own.title = "Dentist"; own.notes = "Bring the card"; own.startDate = now.addingTimeInterval(7200); own.endDate = now.addingTimeInterval(9000); try store.save(own, span: .thisEvent)
        var stores: [EKEventStore] = []      // an event is empty once its store is gone
        func there() -> [String: EKEvent] { let s = EKEventStore(); stores.append(s); return Dictionary(s.events(matching: s.predicateForEvents(withStart: now.addingTimeInterval(-9e5), end: now.addingTimeInterval(9e6), calendars: s.calendars(for: .event).filter { $0.calendarIdentifier == c.calendarIdentifier })).map { ($0.title, $0) }, uniquingKeysWith: { a, _ in XCTFail("twice: \(a.title ?? "")"); return a }) }
        func work(_ t: String, _ days: Double) -> Assignment { var a = Assignment(title: t); a.schoologyID = t; a.dueDate = now.addingTimeInterval(days * 86_400); a.hasTime = true; a.url = "https://demo.schoology.com/assignment/1"; return a }
        var d = AppData(); d.assignments = [work("Cells", 2), work("Poster", 3), work("Map", 4)]; d.tasks = [TaskItem(title: "Atlas", dueDate: DueDate.dateOnly(LocalDate(now, zone: .current).adding(days: 1)))]
        let x = CalendarExporter(file: nil, here: { (d, Date(), .current) }) { id in AppleShelf(EKEventStore(), id) }
        await x.start(c.calendarIdentifier, title: c.title); XCTAssertNil(x.words); var t = there(); XCTAssertEqual(t.keys.sorted(), ["Atlas", "Cells", "Dentist", "Map", "Poster"]); XCTAssertEqual(t["Atlas"]?.isAllDay, true); XCTAssertEqual(t["Cells"]?.startDate.timeIntervalSince1970.rounded(.down), d.assignments[0].dueDate?.timeIntervalSince1970.rounded(.down)); XCTAssertTrue(t["Cells"]?.alarms?.isEmpty ?? true)
        await x.run(); XCTAssertEqual(there().count, 5, "nothing twice")
        // The teacher moves one, the student writes under another and throws a third away.
        d.assignments[0].dueDate = now.addingTimeInterval(6 * 86_400); d.assignments[2].title = "Map of the city"; let s = EKEventStore(), map = try XCTUnwrap(s.event(withIdentifier: XCTUnwrap(t["Map"]?.eventIdentifier))), poster = try XCTUnwrap(s.event(withIdentifier: XCTUnwrap(t["Poster"]?.eventIdentifier))); map.notes = (map.notes ?? "") + "\nAsk Sam"; try s.save(map, span: .thisEvent); try s.remove(poster, span: .thisEvent)
        await x.run(); t = there(); XCTAssertEqual(t.keys.sorted(), ["Atlas", "Cells", "Dentist", "Map of the city"]); XCTAssertEqual(t["Cells"]?.startDate.timeIntervalSince1970.rounded(.down), d.assignments[0].dueDate?.timeIntervalSince1970.rounded(.down)); XCTAssertTrue(t["Map of the city"]?.notes?.hasSuffix("\nAsk Sam") == true); XCTAssertEqual(x.takenOut, 1)
        XCTAssertTrue(ExportMark.isOurs(uid: nil, notes: t["Cells"]?.notes)); XCTAssertFalse(ExportMark.isOurs(uid: t["Dentist"]?.calendarItemExternalIdentifier, notes: t["Dentist"]?.notes))
        let out = await x.stop(takeOut: true); XCTAssertTrue(out); t = there(); XCTAssertEqual(t.keys.sorted(), ["Dentist"]); XCTAssertEqual(t["Dentist"]?.notes, "Bring the card")
        #endif
    }
}
