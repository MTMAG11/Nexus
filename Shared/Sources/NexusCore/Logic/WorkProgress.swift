import Foundation

/// How far along the student is with what is due in a week: altogether and for each course. The same rule as the extension's `core/progress.js`:
/// Schoology saying so (handed in, graded) and the student's own mark both count; work Schoology calls Missing does not, whatever was ticked; what has no date is not part of a week.
public struct WorkProgress: Equatable, Sendable {
    public struct Ring: Identifiable, Equatable, Sendable { public var id: String { course?.uuidString ?? "own" }; public var course: UUID?; public var name: String; public var colorHex: String; public var total = 0; public var done = 0
        public var part: Double { total == 0 ? 0 : Double(done) / Double(total) } }
    public var from: LocalDate; public var to: LocalDate; public var rings: [Ring] = []; public var total = 0; public var done = 0
    /// Of those done: how many Schoology confirms. The rest are the student's own marks.
    public var confirmed = 0
    public var percent: Int { total == 0 ? 0 : done * 100 / total }
    public var isWhole: Bool { total > 0 && done == total }
    /// "3 confirmed by Schoology, 1 marked done by you"
    public var words: String { [confirmed > 0 ? "\(confirmed) confirmed by Schoology" : nil, done > confirmed ? "\(done - confirmed) marked done by you" : nil].compactMap { $0 }.joined(separator: ", ") }

    public static func days(of today: LocalDate, firstWeekday: Int, offset: Int = 0) -> (LocalDate, LocalDate) {
        let from = today.adding(days: -((today.weekday - firstWeekday + 7) % 7) + offset * 7); return (from, from.adding(days: 6))
    }
    public static func week(_ data: AppData, today: LocalDate, now: Date, calendar: Calendar, firstWeekday: Int? = nil, offset: Int = 0) -> WorkProgress {
        let (from, to) = days(of: today, firstWeekday: firstWeekday ?? calendar.firstWeekday, offset: offset); var p = WorkProgress(from: from, to: to), rings: [UUID?: Ring] = [:]
        let missing = Set(data.assignments.lazy.filter(\.isReportedMissing).map { WorkEntry.Ref.assignment($0.id) }), settled = Set(data.assignments.lazy.filter(\.isSettledBySchool).map { WorkEntry.Ref.assignment($0.id) })
        let courses = Dictionary(data.courses.map { ($0.id, $0) }) { a, _ in a }
        for e in WorkList.items(data, now: now, calendar: calendar) {
            guard let day = e.day, day >= from, day <= to else { continue }
            let c = e.courseID.flatMap { courses[$0] }; if c?.hidden == true || c?.archived == true { continue }
            var r = rings[c?.id] ?? Ring(course: c?.id, name: c.map { $0.nickname ?? $0.name } ?? "My tasks", colorHex: c?.colorHex ?? ""); r.total += 1; p.total += 1
            if (e.isDone || settled.contains(e.id)), !missing.contains(e.id) { r.done += 1; p.done += 1; if settled.contains(e.id) { p.confirmed += 1 } }
            rings[c?.id] = r
        }
        let place = Dictionary(data.courses.enumerated().map { ($1.id, $0) }) { a, _ in a }
        p.rings = rings.values.sorted { a, b in let x = a.course.flatMap { place[$0] } ?? .max, y = b.course.flatMap { place[$0] } ?? .max; return x == y ? a.name < b.name : x < y }
        return p
    }
}
