import XCTest
@testable import NexusCore

/// The same cases as the extension's page suite holds for core/progress.js.
final class WorkProgressTests: XCTestCase {
    private let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/New_York")!; c.firstWeekday = 1; return c }()
    private let wednesday = LocalDate(year: 2026, month: 12, day: 30)
    private func at(_ d: LocalDate, _ minute: Int = 600) -> Date { d.instant(minute: minute, in: cal.timeZone) }

    func testAWeekBeginsWhereTheStudentsDoes() {
        XCTAssertEqual(WorkProgress.days(of: wednesday, firstWeekday: 1).0, LocalDate(year: 2026, month: 12, day: 27)); XCTAssertEqual(WorkProgress.days(of: wednesday, firstWeekday: 2).0, LocalDate(year: 2026, month: 12, day: 28))
        XCTAssertEqual(WorkProgress.days(of: LocalDate(year: 2026, month: 12, day: 27), firstWeekday: 2).0, LocalDate(year: 2026, month: 12, day: 21)); XCTAssertEqual(WorkProgress.days(of: wednesday, firstWeekday: 1, offset: 1).1, LocalDate(year: 2027, month: 1, day: 9))
    }
    func testWhatCounts() {
        var d = AppData(); let bio = Course(name: "Biology", colorHex: "#2F7D5B"), art = Course(name: "Art", colorHex: "#2F7D5B"); var gone = Course(name: "Hidden", colorHex: "#2F7D5B"); gone.hidden = true; d.courses = [bio, art, gone]
        func work(_ t: String, _ c: Course, day: Int, _ change: (inout Assignment) -> Void = { _ in }) { var a = Assignment(title: t); a.courseID = c.id; a.dueDate = at(wednesday.adding(days: day)); a.hasTime = true; change(&a); d.assignments.append(a) }
        work("handed in", bio, day: 0) { var i = SchoologyInfo(); i.submission = .submitted; $0.school = i }
        work("ticked", bio, day: 1) { $0.completedAt = self.at(self.wednesday) }
        work("called Missing, ticked all the same", bio, day: -1) { var i = SchoologyInfo(); i.reportedMissing = true; $0.school = i; $0.completedAt = self.at(self.wednesday) }
        work("open", art, day: 3); work("next week", art, day: 4); work("no longer shown", gone, day: 0)
        var own = TaskItem(title: "Return a book"); own.dueDate = at(wednesday); own.completedAt = at(wednesday); d.tasks = [own, TaskItem(title: "Some day")]
        let p = WorkProgress.week(d, today: wednesday, now: at(wednesday), calendar: cal)
        XCTAssertEqual([p.total, p.done, p.confirmed, p.percent], [5, 3, 1, 60]); XCTAssertEqual(p.rings.map(\.name), ["Biology", "Art", "My tasks"]); XCTAssertEqual(p.rings.map { [$0.done, $0.total] }, [[2, 3], [0, 1], [1, 1]])
        XCTAssertEqual(p.words, "1 confirmed by Schoology, 2 marked done by you"); XCTAssertFalse(p.isWhole); XCTAssertEqual(WorkProgress.week(AppData(), today: wednesday, now: at(wednesday), calendar: cal).percent, 0)
    }
}
