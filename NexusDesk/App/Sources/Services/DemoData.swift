#if DEBUG
import Foundation
import NexusCore

/// Made-up data for looking at the app while designing it (Debug builds only, `NEXUSDESK_DEMO=1`, only into an empty
/// "Test data" folder). Nothing here is anyone's record: invented courses, work and times, relative to today.
enum DemoData {
    static func seedIfRequested(_ store: Store) {
        let env = ProcessInfo.processInfo.environment
        guard env["NEXUSDESK_DEMO"] == "1", env["NEXUSDESK_HOME"] != nil, store.data.courses.isEmpty, store.data.tasks.isEmpty else { return }
        let cal = Calendar.current
        func day(_ offset: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
            cal.date(byAdding: .minute, value: hour * 60 + minute, to: cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: Date()))!)!
        }
        _ = try? store.mutate(stamping: false) { d in
            d.preferences.onboardingDone = true
            if let id = env["NEXUSDESK_LOOK"] { var l = LookState(); l.theme = id; d.preferences.look = l }
            let names: [(String, String, String)] = [("Biology 2", "#3E8EDE", "7101"), ("English Literature", "#D9547A", "7102"), ("Algebra 2", "#E8912D", "7103"),
                                                     ("World History", "#8A6BD1", "7104"), ("Spanish 3", "#5FA05A", "7105"), ("Studio Art", "#C9A227", "7106")]
            d.courses = names.map { n in var c = Course(name: n.0, colorHex: n.1); c.schoologyIDs = [n.2]; return c }
            func a(_ title: String, _ course: Int, _ due: Date, time: Bool = true, done: Bool = false, mins: Int? = nil) -> Assignment {
                var x = Assignment(title: title, dueDate: due, hasTime: time)
                x.courseID = d.courses[course].id; x.courseName = d.courses[course].name; x.estimatedMinutes = mins
                if done { x.completedAt = Date() }
                return x
            }
            d.assignments = [
                a("Cell respiration lab report", 0, day(0, 23, 59), mins: 60), a("Chapter 12 reading questions", 1, day(0, 18), mins: 40),
                a("Quadratics problem set 4", 2, day(1, 8, 30), mins: 35), a("Primary source response", 3, day(1, 23, 59)),
                a("Vocabulario unidad 6", 4, day(2, 8, 0), mins: 20), a("Still life, final pass", 5, day(4, 15, 0), mins: 90),
                a("Unit 5 test: Genetics", 0, day(5, 9, 0), mins: 120), a("Essay draft, The Great Gatsby", 1, day(6, 23, 59), mins: 90),
                a("Late: reflection journal", 3, day(-2, 23, 59)), a("Midterm study guide", 2, day(-1, 23, 59), done: true),
            ]
            var t1 = TaskItem(title: "Email Ms. Okafor about the lab partner", dueDate: day(0, 15), hasTime: true); t1.priority = .high
            var t2 = TaskItem(title: "Print permission slip", dueDate: day(1)); t2.priority = .medium
            var t3 = TaskItem(title: "Buy a sketchbook"); t3.category = "Errands"
            var t4 = TaskItem(title: "Practice piano, 30 minutes", dueDate: day(0, 19), hasTime: true)
            d.tasks = [t1, t2, t3, t4]
            var p = Project(name: "Science fair"); p.deadline = day(21); p.colorHex = names[0].1
            p.milestones = [Milestone(title: "Choose a question"), Milestone(title: "Run the experiment"), Milestone(title: "Build the board")]
            var q = Project(name: "College list"); q.icon = "graduationcap.fill"; q.colorHex = "#8A6BD1"
            d.projects = [p, q]
            var e1 = EventItem(title: "Robotics club", start: day(0, 16), end: day(0, 17, 30)); e1.category = .activity; e1.location = "Room 204"
            var e2 = EventItem(title: "Dentist", start: day(2, 15), end: day(2, 16)); e2.category = .appointment
            d.events = [e1, e2]
            var tt = Timetable.starter(.alternatingDays, name: "Fall", start: LocalDate(year: cal.component(.year, from: Date()), month: 1, day: 1), rotationLength: 2, periods: 6)
            tt.classes = d.courses.map { c in var k = SchoolClass(name: c.name, colorHex: c.colorHex); k.courseID = c.id; k.room = "Room \(100 + Int.random(in: 1...40))"; return k }
            tt.periods = tt.classes.enumerated().map { i, k in PeriodDef(label: "\(i + 1)", classID: k.id) }
            for t in tt.templates.indices { for b in tt.templates[t].blocks.indices { tt.templates[t].blocks[b].period = "\(b + 1)" } }
            d.timetables = [tt]
        }
    }
}
#endif
