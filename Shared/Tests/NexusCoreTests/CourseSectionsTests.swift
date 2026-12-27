import XCTest
@testable import NexusCore

/// Which sections of a course stand beside Materials and Grades, and in what order.
final class CourseSectionsTests: XCTestCase {
    func testPinningAndOrder() {
        var s = CourseSections(); let here = ["work", "updates", "members", "app:Desmos"]
        XCTAssertEqual(s.sorted(here), here, "untouched, it is the school's own order")
        s.pin("members", true); s.pin("updates", true); s.pin("members", true); XCTAssertEqual(s.pinned, ["updates", "members"], "never twice")
        s.arrange(["app:Desmos", "members", "work", "updates"]); XCTAssertEqual(s.sorted(here), ["app:Desmos", "members", "work", "updates"]); XCTAssertEqual(s.pinned, ["members", "updates"], "what is pinned follows the order")
        s.pin("app:Canva", true); s.arrange(["updates", "members", "work"]); XCTAssertEqual(s.pinned, ["updates", "members", "app:Canva"], "a section only another course has is not forgotten"); XCTAssertEqual(s.sorted(["app:Desmos", "work"]), ["work", "app:Desmos"])
        s.pin("updates", false); XCTAssertFalse(s.isPinned("updates"))
    }
    func testKeptAndAbsentInOlderData() throws {
        var p = Preferences(); XCTAssertFalse(String(decoding: try JSONEncoder().encode(p), as: UTF8.self).contains("courseSections"), "nothing is written until something is chosen")
        p.courseSections = CourseSections(pinned: ["updates"], order: ["updates", "work"]); XCTAssertEqual(try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(p)), p)
    }

    /// The second semester's section has the same name and label under a new number. It is the one to show; the first stays known.
    func testTheNewSemesterLeads() {
        var d = AppData()
        for id in ["9990", "80200", "80100"] { _ = ExtensionImport.resolveCourses(ImportPayload(format: ImportPayload.formatName, formatVersion: 1, courses: [.init(id: id, name: "Biology", section: "Period 2")], assignments: []), in: &d, now: Date()) }
        XCTAssertEqual(d.courses.count, 1); XCTAssertEqual(d.courses[0].sections, ["80200", "80100", "9990"], "by number, not by letters")
        XCTAssertEqual(d.courses[0].schoologyIDs, ["80100", "80200", "9990"], "what is stored is as before")
    }
}
