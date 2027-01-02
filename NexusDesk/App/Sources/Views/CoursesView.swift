import SwiftUI
import NexusCore
import NexusArt

/// What a course has outstanding, in one place for the cards and the header.
@MainActor
struct CourseFacts {
    var open = 0, overdue = 0
    var next: Assignment?
    init(_ course: Course, model: AppModel) {
        let mine = model.data.assignments.filter { $0.deletedAt == nil && $0.courseID == course.id && $0.isOpen }
        open = mine.count
        overdue = mine.filter { $0.isOverdue(now: model.now, calendar: model.schoolCalendar) }.count
        next = mine.filter { $0.dueDate != nil && $0.standing(now: model.now, calendar: model.schoolCalendar) == .open }.min { $0.dueDate! < $1.dueDate! }
    }
    var line: String {
        var parts: [String] = []
        parts.append(open == 0 ? "Nothing open" : "\(open) open")
        if overdue > 0 { parts.append("\(overdue) overdue") }
        return parts.joined(separator: " · ")
    }
}

/// How the courses are laid out: the student's choice, not the window's.
enum CourseShape: String { case large, small, list }

/// All your courses: as large covers, as small ones, or as a list with more said about each.
struct CoursesOverview: View {
    @Environment(\.desk) private var desk
    @Environment(AppModel.self) private var model
    var query = ""
    var shape = CourseShape.large
    var edit: (Course) -> Void

    var body: some View {
        let key = TextNormalize.key(query), courses = model.sidebarCourses.filter { key.isEmpty || TextNormalize.key(model.courseLabel($0) + " " + $0.name).contains(key) }
        ScrollView {
            Group {
                if courses.isEmpty {
                    if key.isEmpty { DeskEmpty(icon: "graduationcap", title: "No courses yet", detail: "They show up here after you sign in to Schoology, or from Nexus in Chrome.").padding(.top, 40) }
                    else { DeskEmpty(icon: "magnifyingglass", title: "No matches", detail: "None of your courses is called “\(query)”.").padding(.top, 40) }
                } else {
                    switch shape {
                    case .large: LazyVGrid(columns: CourseCard.columns(desk), spacing: 22) { ForEach(courses) { CourseCard(course: $0) } }
                    case .small: LazyVGrid(columns: [GridItem(.adaptive(minimum: 176, maximum: 300), spacing: 16)], spacing: 16) { ForEach(courses) { CourseTile(course: $0) } }
                    case .list: VStack(spacing: 0) { ForEach(courses) { c in CourseLine(course: c); if c.id != courses.last?.id { Rectangle().fill(desk.border).frame(height: 1).padding(.leading, 116) } } }.deskSurface(padding: 8)
                    }
                }
            }
            .pageInset().padding(.bottom, 32).padding(.top, 2)
        }
    }
}

/// A course as little more than its cover.
private struct CourseTile: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var course: Course
    @State private var hover = false
    var body: some View {
        let _ = model.gradesRevision
        let facts = CourseFacts(course, model: model), shape = RoundedRectangle(cornerRadius: desk.cardRadius == 0 ? 0 : desk.cardRadius + 2, style: .continuous)
        Button { model.selectedCourseID = course.id; model.section = .school } label: {
            VStack(alignment: .leading, spacing: 0) {
                CoverView(course: course, pointed: hover).frame(height: 84).frame(maxWidth: .infinity).overlay(alignment: .topLeading) { GradePill(course: course).padding(8) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.courseLabel(course)).font(desk.font(13.5, .semibold, heading: true)).foregroundStyle(desk.ink(course.colorHex)).lineLimit(1)
                    Text(facts.line).font(desk.font(12)).foregroundStyle(facts.overdue > 0 ? desk.danger : desk.muted).lineLimit(1)
                }.padding(.horizontal, 12).padding(.vertical, 9)
            }
            .background(desk.surface.opacity(desk.style.fillOpacity), in: shape).clipShape(shape).overlay(shape.strokeBorder(desk.border, lineWidth: max(0.75, desk.style.line)))
            .shadow(color: .black.opacity(hover ? 0.16 : 0.05), radius: hover ? 12 : 4, y: hover ? 6 : 1).offset(y: hover ? -2 : 0).animation(.snappy(duration: 0.2), value: hover).contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hover = $0 }
    }
}

/// A course as a line: what is next, how much is open, where the grade stands and has been.
private struct CourseLine: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var course: Course
    var body: some View {
        let _ = model.gradesRevision
        let facts = CourseFacts(course, model: model), grade = model.gradesHidden ? nil : model.grade(for: course)
        HStack(spacing: 14) {
            CoverView(course: course, still: true).frame(width: 92, height: 50).clipShape(RoundedRectangle(cornerRadius: desk.cardRadius == 0 ? 0 : 9, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(model.courseLabel(course)).font(desk.font(14.5, .semibold, heading: true)).foregroundStyle(desk.ink(course.colorHex)).lineLimit(1)
                Text(facts.next.flatMap { n in n.dueDate.map { "\(n.title), \(Format.due($0, hasTime: n.hasTime))" } } ?? "Nothing coming up").font(desk.font(12.5)).foregroundStyle(desk.muted).lineLimit(1)
            }
            Spacer(minLength: 10)
            Text(facts.line).font(desk.font(12.5)).foregroundStyle(facts.overdue > 0 ? desk.danger : desk.muted).lineLimit(1).frame(width: 130, alignment: .trailing)
            if let grade, grade.series.count > 1 { Sparkline(series: grade.series, color: Color(hex: course.colorHex), showsEnd: false).frame(width: 84, height: 24) } else { Color.clear.frame(width: 84, height: 24) }
            GradePill(course: course).frame(width: 104, alignment: .trailing)
        }.hoverRow().rowAction { model.selectedCourseID = course.id; model.section = .school }
    }
}

/// The grade in a pale pill, in the course's own colour. Nothing where there is none.
struct GradePill: View {
    @Environment(AppModel.self) private var model
    var course: Course
    var body: some View {
        if let g = model.grade(for: course) {
            Text(model.gradesHidden ? "•••" : [g.pct.map { $0.formatted(.number.precision(.fractionLength(0...1))) + "%" }, g.letter.isEmpty ? nil : g.letter].compactMap { $0 }.joined(separator: " · "))
                .font(.system(size: 12, weight: .semibold)).monospacedDigit().foregroundStyle(Color(hex: ThemeInk.readable(course.colorHex, on: ["#f4f4f6"], ratio: 5))).lineLimit(1).fixedSize()
                .padding(.horizontal, 10).frame(height: 24).background(.white.opacity(0.92), in: Capsule()).shadow(color: .black.opacity(0.15), radius: 3, y: 1)
        }
    }
}

/// A course as its picture, its grade on it, and under it what comes next: tick it here, or go straight to its materials, work or grades.
struct CourseCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var course: Course
    @State private var hover = false
    @State private var editing = false
    static func columns(_ d: DeskTheme) -> [GridItem] { [GridItem(.adaptive(minimum: CGFloat(d.style.cardMin), maximum: 460), spacing: 22)] }

    var body: some View {
        let _ = model.gradesRevision
        let facts = CourseFacts(course, model: model), grade = model.grade(for: course), color = Color(hex: course.colorHex)
        let shape = RoundedRectangle(cornerRadius: desk.cardRadius == 0 ? 0 : desk.cardRadius + 6, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            Button { model.school.go(course.id, model.school.hasPages ? "materials" : "work") } label: {
                CoverView(course: course, pointed: hover).frame(height: 128).frame(maxWidth: .infinity)
                    .overlay(alignment: .topLeading) { GradePill(course: course).padding(10) }
                    .overlay(alignment: .topTrailing) { if course.pinned == true { Image(systemName: "pin.fill").font(.system(size: 10)).foregroundStyle(.white).shadow(radius: 2).padding(12) } }
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("\(model.courseLabel(course)), \(facts.line)\(model.gradesHidden ? "" : grade.map { ", grade \($0.letter)" } ?? "")")
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    if let i = course.icon, !i.isEmpty { Text(i).font(.system(size: 15)) }
                    Text(model.courseLabel(course)).font(desk.font(15.5, .semibold, heading: true)).foregroundStyle(desk.ink(course.colorHex)).lineLimit(1)
                }.accessibilityHidden(true)
                HStack(spacing: 8) {
                    if let n = facts.next, let due = n.dueDate {
                        CheckButton(done: false, color: color, label: n.title) { model.toggleAssignment(n.id) }.padding(-2)
                        Text(n.title).lineLimit(1); Spacer(minLength: 6); Text(Format.dueDay(due, hasTime: n.hasTime)).foregroundStyle(desk.muted).fixedSize()
                    } else { Text(facts.overdue > 0 ? "\(facts.overdue) overdue" : "Nothing coming up").foregroundStyle(facts.overdue > 0 ? desk.danger : desk.muted).frame(height: 20) }
                }.font(desk.font(13)).contentShape(Rectangle()).onTapGesture { if let n = facts.next { if model.school.hasPages { model.school.show(n.id) } else { model.editor = .assignment(n, isNew: false) } } }
                HStack(spacing: 4) {
                    tool("folder", "Materials", 0) { model.school.go(course.id, "materials") }
                    tool("checklist", "Work", facts.open) { model.school.go(course.id, "work") }
                    tool("chart.bar", "Grades", 0) { if model.school.hasPages { model.school.go(course.id, "grades") } else { model.section = .grades } }
                    Spacer()
                    Button { editing = true } label: { Image(systemName: "ellipsis").frame(width: 30, height: 26).contentShape(Rectangle()) }.buttonStyle(.plain).foregroundStyle(desk.muted).opacity(hover ? 1 : 0).help("Name, color and picture").accessibilityLabel("Edit \(model.courseLabel(course))")
                }.padding(.top, 2)
            }
            .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 10)
        }
        .background(desk.surface.opacity(desk.style.fillOpacity), in: shape).clipShape(shape)
        .overlay(shape.strokeBorder(desk.border.opacity(desk.native ? 0.6 : 1), lineWidth: max(0.75, desk.style.line)))
        .background { if desk.style.hardShadow > 0 { shape.fill(.black.opacity(desk.isDark ? 0.5 : 0.24)).offset(x: desk.style.hardShadow, y: desk.style.hardShadow) } }
        .shadow(color: .black.opacity(desk.style.hardShadow > 0 ? 0 : hover ? 0.18 : 0.06), radius: hover ? 16 : 6, y: hover ? 8 : 2)
        .offset(y: hover ? -2 : 0).animation(.snappy(duration: 0.2), value: hover).onHover { hover = $0 }
        .contextMenu { Button("Open") { model.selectedCourseID = course.id; model.section = .school }; Button("Edit Course…") { editing = true }; Button("Change the Picture…") { model.openStudio(.covers) } }
        .sheet(isPresented: $editing) { CourseEditor(course: course) }
    }
    private func tool(_ icon: String, _ name: String, _ count: Int, _ go: @escaping () -> Void) -> some View { CardTool(icon: icon, name: name, count: count, color: course.colorHex, go: go) }
}
private struct CardTool: View {
    @Environment(\.desk) private var desk
    var icon: String, name: String, count: Int, color: String, go: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: go) {
            HStack(spacing: 5) { Image(systemName: icon).font(.system(size: 13.5)); if count > 0 { Text("\(count)").font(.system(size: 10.5, weight: .bold)).monospacedDigit().foregroundStyle(.white).padding(.horizontal, 5).frame(minWidth: 17, minHeight: 17).background(Color(hex: ThemeInk.readable(color, on: ["#ffffff"], ratio: 4.5)), in: Capsule()) } }
                .foregroundStyle(hover ? desk.text : desk.muted).padding(.horizontal, 8).frame(height: 28).background(desk.surface2.opacity(hover ? 1 : 0), in: RoundedRectangle(cornerRadius: min(8, desk.style.controlCorner + 2), style: .continuous)).contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hover = $0 }.help(name).accessibilityLabel(count > 0 ? "\(name), \(count)" : name)
    }
}

/// The head of one course: its cover, its name, what is outstanding, and its grade when shared.
struct CourseHeader: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var course: Course
    /// The grade with its curve, where grades are what the page is about. Everywhere else the cover says it in one word.
    var showsPanel = true
    var edit: () -> Void

    var body: some View {
        let _ = model.gradesRevision
        let facts = CourseFacts(course, model: model)
        let grade = model.grade(for: course)
        let color = Color(hex: course.colorHex)
        let shape = RoundedRectangle(cornerRadius: desk.cardRadius + 8, style: .continuous)
        VStack(spacing: 0) {
            CoverView(course: course)
                .frame(height: min(190, max(136, (course.coverHeight ?? 112) * 1.25)))
                .overlay(alignment: .bottom) { LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom).frame(height: 92) }
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(model.courseLabel(course)).font(desk.font(28, heading: true)).foregroundStyle(.white).shadow(color: .black.opacity(0.35), radius: 6, y: 1)
                        Text([meets, facts.line].compactMap { $0 }.joined(separator: " · "))
                            .font(desk.font(13)).foregroundStyle(.white.opacity(0.88)).lineLimit(1)
                    }
                    .padding(.horizontal, 20).padding(.bottom, 14)
                }
                .overlay(alignment: .bottomTrailing) {
                    if !showsPanel, !model.gradesHidden, let grade, let said = grade.pct.map({ $0.formatted(.number.precision(.fractionLength(0...1))) + "%" }) ?? (grade.letter.isEmpty ? nil : grade.letter) {
                        Button { model.school.path = []; model.school.tab = "grades" } label: { Text(said).font(desk.font(15, .semibold)).monospacedDigit().foregroundStyle(.black).padding(.horizontal, 13).frame(height: 30).background(.white.opacity(0.93), in: Capsule()).contentShape(Capsule()) }
                            .buttonStyle(.plain).padding(16).help("Grades").accessibilityLabel("Grade \(said)")
                    }
                }
                .overlay(alignment: .topTrailing) {
                    HStack(spacing: 8) {
                        Button { model.selectedCourseID = nil } label: { Label("All courses", systemImage: "chevron.left") }
                            .buttonStyle(.plain).foregroundStyle(.white).font(desk.font(12.5, .medium)).padding(.horizontal, 12).frame(height: 28).deskGlass(Capsule(), interactive: true)
                        Button(action: edit) { Image(systemName: "ellipsis") }
                            .buttonStyle(.plain).foregroundStyle(.white).frame(width: 34, height: 28).deskGlass(Capsule(), interactive: true).help("Edit Course")
                    }
                    .padding(12)
                }
            Rectangle().fill(color).frame(height: 3)
            if showsPanel, let grade {
                Group {
                    if model.gradesHidden { HStack { Text("Grades are hidden").foregroundStyle(desk.muted); Spacer(); GradeEye() } }
                    else { CourseGradePanel(grade: grade, color: color).overlay(alignment: .bottomTrailing) { GradeEye(words: false).offset(x: 10, y: 8) } }
                }
                .padding(.horizontal, 20).padding(.vertical, model.gradesHidden ? 10 : 16)
                .frame(maxWidth: .infinity, alignment: .leading).background(desk.surface)
            }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(desk.border.opacity(0.7), lineWidth: 0.75))
        .shadow(color: .black.opacity(0.14), radius: 14, y: 6)
    }
    private var meets: String? {
        guard let b = CourseMeets.next(course.id, model.data, today: model.schoolToday, now: model.now, zone: model.schoolZone) else { return nil }
        if b.start <= model.now { return "Now, until " + model.schoolTime(b.end) }
        let day = LocalDate(b.start, zone: model.schoolZone), n = model.schoolToday.days(until: day)
        return (n == 0 ? "Today" : n == 1 ? "Tomorrow" : n < 7 ? model.date(day).formatted(.dateTime.weekday(.wide)) : Format.day(b.start)) + " " + model.schoolTime(b.start)
    }
}

/// How a page inside a course begins: the course's picture, low, with the page's name on it and a line in the course's color.
struct CourseBanner: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var course: Course, title: String, under = ""
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: desk.cardRadius + 4, style: .continuous)
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.courseLabel(course)).font(desk.font(12.5, .medium)).opacity(0.92)
                Text(title).font(desk.font(24, .semibold, heading: true)).lineLimit(3).fixedSize(horizontal: false, vertical: true).textSelection(.enabled).accessibilityAddTraits(.isHeader)
                if !under.isEmpty { Text(under).font(desk.font(13)).opacity(0.92) }
            }
            .foregroundStyle(.white).shadow(color: .black.opacity(0.35), radius: 5, y: 1)
            .padding(.horizontal, 20).padding(.top, 34).padding(.bottom, 13).frame(maxWidth: .infinity, minHeight: 112, alignment: .bottomLeading)
            .background { CoverView(course: course).overlay { LinearGradient(colors: [.black.opacity(0.1), .black.opacity(0.68)], startPoint: .top, endPoint: .bottom) }.clipped() }
            Rectangle().fill(Color(hex: course.colorHex)).frame(height: 3)
        }.clipShape(shape).overlay(shape.strokeBorder(desk.border.opacity(0.7), lineWidth: 0.75))
    }
}
/// What is still to do in the course and how its grade moved, beside whatever is read of it.
struct CourseBeside: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var course: Course, shown: String
    private func open(_ m: AppModel) -> [WorkEntry] { shown == "work" ? [] : WorkList.groups(m.workItems, courseID: course.id, now: m.now, calendar: m.schoolCalendar).filter { ![.settled, .past, .undated, .done].contains($0.kind) }.flatMap(\.items) }
    private func moved(_ m: AppModel) -> [CourseGrade.Change] { shown == "grades" || m.gradesHidden ? [] : Array((m.grade(for: course)?.changes ?? []).sorted { $0.at > $1.at }.prefix(4)) }
    func isEmpty(_ m: AppModel) -> Bool { open(m).isEmpty && moved(m).isEmpty }
    var body: some View {
        let work = open(model), marks = moved(model)
        VStack(alignment: .leading, spacing: 24) {
            if !work.isEmpty { VStack(alignment: .leading, spacing: 10) { HomeTitle("To do"); ForEach(work.prefix(4)) { TodoCard(item: $0) } } }
            if !marks.isEmpty { VStack(alignment: .leading, spacing: 10) {
                HomeTitle("Grade changes")
                Rows { ForEach(Array(marks.enumerated()), id: \.offset) { _, c in VStack(alignment: .leading, spacing: 1) { Text(c.n.isEmpty ? c.t.capitalized : c.n).font(desk.font(13)).lineLimit(2); Text(c.line).font(desk.font(12)).monospacedDigit().foregroundStyle(desk.muted) }.hoverRow() } }
            } }
        }
    }
}
