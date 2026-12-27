import Foundation
import NexusCore

/// An invented student, for looking around and for tests: the same for the same day, every time. Nothing here is anyone's record.
enum SampleData {
    enum Scene: String, CaseIterable { case busy, weekend, holiday, empty }
    static let account = SyncAccount(host: "demo.schoology.com", userId: "1")
    static let zone = TimeZone(identifier: "America/Los_Angeles")!
    static let courses: [(String, String, String, String)] = [
        ("Biology 2", "#3E8EDE", "7101", "Room 112"), ("English Literature", "#D9547A", "7102", "Room 204"), ("Algebra 2", "#E8912D", "7103", "Room 118"),
        ("World History", "#8A6BD1", "7104", "Room 220"), ("Spanish 3", "#5FA05A", "7105", "Room 131"), ("Studio Art", "#C9A227", "7106", "Art studio")]

    /// The same thing has the same id each time, so a repeated reading finds it.
    static func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-4000-8000-%012d", n))! }

    static func fill(_ store: Store, scene: Scene, now: Date) throws {
        let today = LocalDate(now, zone: zone)
        try store.mutate(stamping: false) { d in
            d.preferences.onboardingDone = true; d.preferences.schoolTimeZone = zone.identifier
            d.syncLink = SyncLink(account: account, now: now)
        }
        guard scene != .empty else { return }
        try store.mutate { d in
            ExtensionImport.apply(payload(now: now), to: &d, now: now)
            for (i, c) in courses.enumerated() { if let j = d.courses.firstIndex(where: { $0.schoologyIDs == [c.2] }) { d.courses[j].colorHex = c.1; d.courses[j].order = i } }
            func course(_ n: Int) -> UUID? { d.courses.first { $0.schoologyIDs == [courses[n].2] }?.id }
            func at(_ days: Int, _ h: Int, _ m: Int = 0) -> Date { today.adding(days: days).instant(minute: h * 60 + m, in: zone) }
            func task(_ n: Int, _ title: String, _ due: Date?, time: Bool = false, _ edit: (inout TaskItem) -> Void = { _ in }) { var t = TaskItem(title: title, dueDate: due, hasTime: time); t.id = id(n); t.createdAt = now; t.modifiedAt = now; edit(&t); d.tasks.append(t) }
            task(1, "Email Ms. Okafor about the lab partner", at(0, 15), time: true) { $0.priority = .high }
            task(2, "Print permission slip", DueDate.dateOnly(today.adding(days: 1))) { $0.priority = .medium }
            task(3, "Buy a sketchbook", nil) { $0.category = "Errands"; $0.courseID = course(5) }
            task(4, "Practice piano, 30 minutes", at(0, 19), time: true) { $0.recurrence = RecurrenceRule(frequency: .daily) }
            func event(_ n: Int, _ title: String, _ s: WallTime, _ e: WallTime, _ category: EventCategory, _ place: String = "", weekly: Bool = false, allDay: Bool = false) {
                var x = EventItem(title: title, start: now, end: now, allDay: allDay); x.id = id(n); x.category = category; x.location = place
                x.wall = EventWall(start: s, end: e); if weekly { x.recurrence = RecurrenceRule(frequency: .weekly) }; d.events.append(x)
            }
            func w(_ days: Int, _ h: Int, _ m: Int = 0) -> WallTime { WallTime(today.adding(days: days), minute: h * 60 + m) }
            event(21, "Robotics club", w(0, 16), w(0, 17, 30), .activity, "Room 204", weekly: true)
            event(22, "Dentist", w(2, 15), w(2, 16), .appointment)
            event(23, "Family trip", w(3, 0), w(5, 0), .personal, allDay: true)
            var t = Timetable.starter(.alternatingDays, name: "Fall", start: LocalDate(year: today.year, month: 1, day: 1), rotationLength: 2, periods: 6)
            t.classes = courses.indices.map { i in var k = SchoolClass(name: courses[i].0, colorHex: courses[i].1); k.id = id(40 + i); k.courseID = course(i); k.room = courses[i].3; return k }
            t.periods = t.classes.enumerated().map { PeriodDef(label: "\($0 + 1)", classID: $1.id) }
            for i in t.templates.indices { for b in t.templates[i].blocks.indices { t.templates[i].blocks[b].period = "\(b + 1)" } }
            if scene == .holiday { t.exceptions = [ScheduleException(start: today.adding(days: -1), end: today.adding(days: 6), name: "Winter break", kind: .closed)] }
            t.id = id(60); d.timetables = [t]
        }
    }

    /// What the invented Schoology says, written the way the page readers write it.
    static func payload(now: Date) -> ImportPayload {
        let today = LocalDate(now, zone: zone), iso = ISO8601DateFormatter()
        func item(_ n: Int, _ title: String, _ course: Int, _ days: Int, _ h: Int?, _ m: Int = 0, folder: [String], _ text: String = "", kind: String = "assignment", links: [ResourceLink] = [], edit: (inout ImportPayload.Item) -> Void = { _ in }) -> ImportPayload.Item {
            var i = ImportPayload.Item(title: title); let c = courses[course], day = today.adding(days: days)
            i.schoologyId = "\(810000 + n)"; i.courseId = c.2; i.courseName = c.0; i.host = account.host; i.kind = kind; i.folder = folder
            i.url = "https://demo.schoology.com/assignment/\(810000 + n)"; i.due = h.map { iso.string(from: day.instant(minute: $0 * 60 + m, in: zone)) } ?? day.description
            i.description = text; i.descriptionComplete = true; i.resources = links; i.checkedAt = iso.string(from: now); edit(&i); return i
        }
        let pdf = ResourceLink(title: "Lab handout.pdf", url: "https://demo.schoology.com/attachment/5501/lab-handout.pdf"), site = ResourceLink(title: "Cell respiration, animated", url: "https://example.org/respiration")
        return ImportPayload(format: ImportPayload.formatName, formatVersion: 1, complete: true, courses: courses.map { .init(id: $0.2, name: $0.0, complete: true, scannedAt: iso.string(from: now)) }, assignments: [
            item(1, "Cell respiration lab report", 0, 0, 23, 59, folder: ["Unit 5", "Labs"], "Write up the yeast experiment: question, method, results and what you would change.\n\nUse the table from class.", links: [pdf, site]),
            item(2, "Chapter 12 reading questions", 1, 0, 18, folder: ["The Great Gatsby"], "Answer questions 1 to 6 in full sentences."),
            item(3, "Quadratics problem set 4", 2, 1, 8, 30, folder: ["Unit 4"], "Problems 1 to 20, odd numbers only."),
            item(4, "Primary source response", 3, 1, 23, 59, folder: ["Industrial Revolution"]),
            item(5, "Vocabulario, unidad 6", 4, 2, 8, folder: ["Unidad 6"]),
            item(6, "Still life, final pass", 5, 4, 15, folder: ["Drawing"]),
            item(7, "Unit 5 test: Genetics", 0, 5, 9, folder: ["Unit 5"], kind: "assessment"),
            item(8, "Essay draft, The Great Gatsby", 1, 6, 23, 59, folder: ["The Great Gatsby"]),
            item(9, "Reflection journal", 3, -2, 23, 59, folder: ["Industrial Revolution"]) { $0.overdue = true; $0.submission = "missing" },
            item(10, "Problem set 3", 2, -3, 8, 30, folder: ["Unit 4"]) { $0.submission = "submitted"; $0.grade = "19 / 20" },
        ], account: account, schoolTimeZone: zone.identifier)
    }

    static func grades(now: Date) -> GradeSnapshot {
        let ms = now.timeIntervalSince1970 * 1000, day = 86_400_000.0
        func course(_ letter: String, _ pct: Double, _ from: Double, _ changes: [(String, String, String, String, Double)]) -> CourseGrade {
            var series: [[Double]] = []
            for i in 0..<12 {
                let n = Double(i), line: Double = from + (pct - from) * n / 11, wave: Double = sin(n * 1.3) * 0.6
                series.append([ms - (12 - n) * 4 * day, i == 11 ? pct : ((line + wave) * 100).rounded() / 100])
            }
            let marks = changes.map { c in CourseGrade.Change(t: c.0, n: c.1, from: c.2, to: c.3, at: ms - c.4 * day, p: "Semester 1") }
            return CourseGrade(period: "Semester 1", letter: letter, pct: pct, at: ms - 7_200_000, src: "schoology", series: series, changes: marks)
        }
        return GradeSnapshot(v: 1, at: ms, courses: [
            "7101": course("A-", 91.4, 87.5, [("graded", "Lab: enzymes", "", "18 / 20", 7), ("graded", "Unit 4 test", "", "92 / 100", 3)]), "7102": course("B+", 88.2, 90.5, [("graded", "Gatsby essay outline", "", "42 / 50", 2)]),
            "7103": course("B", 84.9, 79, [("graded", "Problem set 3", "", "19 / 20", 6), ("rescored", "Quiz 5", "14 / 20", "17 / 20", 1)]), "7104": course("A", 94, 92.8, []), "7105": course("A-", 90.1, 90.1, [])], account: account)
    }

    /// The course pages of the sample student, as a signed-in phone would have kept them.
    static func pages(in home: URL, now: Date) {
        let shelf = PageShelf(home), base = "https://\(account.host)"
        func item(_ id: String, _ kind: String, _ title: String, _ path: String, folder: String? = nil, color: String? = nil, about: String? = nil, note: String? = nil, work: String? = nil, files: [MaterialItem.PageFile]? = nil) -> MaterialItem { MaterialItem(id: id, kind: kind, title: title, url: base + path, folder: folder, color: color, about: about, note: note, work: work, files: files) }
        for c in courses {
            let id = c.2; func at(_ p: String) -> String { "\(base)/course/\(id)/\(p)" }
            var page = MaterialPage(found: true); let first = id == courses[0].2 || c.0 == "Biology 2"      // no two courses alike, or one shown for another goes unseen
            page.sections = [.init(key: "materials", title: "Materials", url: at("materials")), .init(key: "updates", title: "Updates", url: at("updates"), count: 2), .init(key: "student_grades", title: "Grades", url: at("student_grades")), .init(key: "student_mastery", title: "Mastery", url: at("student_mastery")), .init(key: "members", title: "Members", url: at("members")), .init(key: "app:Desmos", title: "Desmos", url: base + "/apps/1/run/course/\(id)", tool: true)]
            page.items = [item("f1", "folder", first ? "Unit 5" : "Chapter 3", "/course/\(id)/materials?f=1", folder: "1", color: "green"), item("f2", "folder", first ? "Unit 4" : "Chapter 2", "/course/\(id)/materials?f=2", folder: "2", color: "blue"), item("f3", "folder", "Extra practice", "/course/\(id)/materials?f=3", folder: "3", color: "orange"),
                item("s", "file", "Syllabus.pdf", "/attachment/900/source/syllabus.pdf"), item("p", "page", "How this class works", "/page/901", about: "Late work, retakes and where to find help"), item("l", "link", "Interactive cell model", "/course/\(id)/materials/link/view/902"), item("d", "discussion", "Introduce yourself", "/course/\(id)/materials/discussion/view/903")]
            shelf.keep(page, PageShelf.materials(id, nil), at: now)
            for f in ["1", "2", "3"] { shelf.keep(MaterialPage(found: true, items: [item("g\(f)", "folder", "Labs", "/course/\(id)/materials?f=4", folder: "4", color: "purple"), item("n\(f)", "file", "Notes, week \(f).pdf", "/attachment/91\(f)/source/notes.pdf"), item("q\(f)", "page", "Key vocabulary", "/page/92\(f)")]), PageShelf.materials(id, f), at: now) }
            shelf.keep(MaterialPage(found: true, items: [item("h", "file", "Lab safety.pdf", "/attachment/950/source/safety.pdf")]), PageShelf.materials(id, "4"), at: now)
            shelf.keep(FeedPage(found: true, items: [.init(id: "u1", who: "Ms. Okafor", text: "Lab groups are posted. Bring closed shoes on Thursday.", at: now.timeIntervalSince1970 - 90_000), .init(id: "u2", who: "Ms. Okafor", text: "Slides from today are in Unit 5.", at: now.timeIntervalSince1970 - 260_000, comments: 3)]), "updates-\(id)", at: now)
        }
        func work(_ id: String, _ title: String, _ s: Double?, _ m: Double, _ due: String, _ comment: String? = nil, missing: Bool? = nil) -> CourseReport.Item { .init(id: id, title: title, score: s, max: m, missing: missing, graded: s != nil, comment: comment, due: due) }
        let tests = CourseReport.Category(id: "t", name: "Tests", weight: 60, grade: .init(percent: 90.5), items: [work("1", "Unit 4 test", 92, 100, "Dec 4", "Clear diagrams. Label every axis next time."), work("2", "Unit 3 test", 89, 100, "Nov 6")])
        let labs = CourseReport.Category(id: "l", name: "Labs", weight: 40, grade: .init(percent: 92.75), items: [work("3", "Lab: enzymes", 18, 20, "Nov 30"), work("4", "Lab: osmosis", 19.1, 20, "Nov 13"), work("5", "Cell respiration lab report", nil, 20, "Dec 16")])
        shelf.keep(GradePage(found: true, course: CourseReport(id: "7101", title: "Biology 2", grade: .init(percent: 91.4, letter: "A-"), periods: [.init(id: "p1", name: "Semester 1", weight: nil, grade: .init(percent: 91.4, letter: "A-"), categories: [tests, labs], items: [])]), left: 0), PageShelf.grades("7101"), at: now)
        // What people wrote.
        let d = "\(base)/course/7101/materials/discussion/view/903"
        shelf.keep(DiscussionPage(found: true, title: "Introduce yourself", text: "Say who you are and one thing you want to find out this year.", who: "Posted by Ms. Okafor", posts: [.init(id: "p1", who: "Sam Rivera", when: "Aug 18 at 7:40 pm", text: "I’m Sam. I want to know why some frogs can freeze and wake up again."), .init(id: "p2", who: "Ms. Okafor", admin: true, when: "Aug 19 at 8:05 am", text: "We get there in Unit 6. Look up the wood frog.", depth: 1), .init(id: "p3", who: "Priya Nair", when: "Aug 19 at 4:12 pm", text: "I want to see an enzyme work with my own eyes.")], canPost: true), "talk-903", at: now)
        shelf.keep(NotePage(found: true, items: [.init(id: "n1", text: "Ms. Okafor commented on Lab: enzymes", when: "9:12 am", day: "Today", url: base + "/assignment/810001", kind: "talk"), .init(id: "n2", text: "Unit 4 test has a new grade in Biology 2", when: "8:40 am", day: "Today", url: base + "/course/7101/student_grades", kind: "grade"), .init(id: "n3", text: "Introduce yourself has a new post in Biology 2", when: "4:12 pm", day: "Yesterday", url: d, kind: "talk")]), "notifications", at: now)
        shelf.keep(MessagePage(found: true, items: [.init(id: "m1", title: "Robotics on Thursday", text: "We start at 4. Bring the battery if you have it.", who: "Mr. Lindqvist", when: "9:30 am", url: base + "/messages/view/1", isNew: true), .init(id: "m2", title: "Recommendation letter", text: "Happy to write it. Send me your activities by January.", who: "Ms. Okafor", when: "Dec 11", url: base + "/messages/view/2")]), "messages", at: now)
        shelf.keep(FeedPage(found: true, items: [.init(id: "h1", who: "Ms. Okafor", place: "Biology 2", text: "Lab groups are posted. Bring closed shoes on Thursday.", at: now.timeIntervalSince1970 - 90_000), .init(id: "h2", who: "Ms. Alvarez", place: "Alder High School", text: "The library stays open until 6 during finals.", at: now.timeIntervalSince1970 - 180_000)]), "updates-home", at: now)
        let handed = base + "/assignment/810001/dropbox/view/1?revision=1"
        shelf.keep(WorkPage(found: true, submit: base + "/assignment/810001/dropbox/submit", mine: [.init(title: "Draft, on time", url: handed)], comments: 1, rubric: true, talk: [.init(id: "c1", who: "Priya Nair", when: "Yesterday at 6:20 pm", text: "Do we count the control tube?")], criteria: [.init(title: "Method", about: "Somebody else could repeat it", levels: [.init(title: "10", about: "Every step, with amounts"), .init(title: "6", about: "Most steps"), .init(title: "0", about: "Missing")]), .init(title: "Conclusion", about: "", levels: [.init(title: "10", about: "Answers the question from the results"), .init(title: "5", about: "States a result only")])]), "work-810001", at: now)
        shelf.keep(SubmissionPage(found: true, when: "Yesterday", status: "On time", items: [.init(id: "f1", who: "Ms. Okafor", admin: true, when: "9:12 am", text: "Good start. Say how you kept the temperature steady.")]), "handed-810001", at: now)
    }
}
