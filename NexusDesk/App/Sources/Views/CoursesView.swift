import SwiftUI
import NexusCore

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

/// All your courses as covers: the picture you chose, the grade if you share it, and what is waiting.
struct CoursesOverview: View {
    @Environment(\.desk) private var desk
    @Environment(AppModel.self) private var model
    var edit: (Course) -> Void

    var body: some View {
        let courses = model.sidebarCourses
        ScrollView {
            if courses.isEmpty {
                DeskEmpty(icon: "graduationcap", title: "No courses yet", detail: "Courses appear when you connect Schoology through the extension or the calendar feed.")
                    .padding(.top, 40)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: CGFloat(desk.style.cardMin) + 10, maximum: CGFloat(desk.style.cardMin) + 130), spacing: 18)], spacing: 18) {
                    ForEach(courses) { c in
                        CourseCard(course: c) { model.selectedCourseID = c.id }
                            .contextMenu { Button("Edit Course…") { edit(c) } }
                    }
                }
                .padding(.horizontal, 28).padding(.bottom, 32).padding(.top, 4)
            }
        }
    }
}

struct CourseCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var course: Course
    var open: () -> Void
    @State private var hover = false

    var body: some View {
        let _ = model.gradesRevision
        let facts = CourseFacts(course, model: model)
        let grade = model.grade(for: course)
        let color = Color(hex: course.colorHex)
        let shape = RoundedRectangle(cornerRadius: desk.cardRadius + 6, style: .continuous)
        Button(action: open) {
            VStack(alignment: .leading, spacing: 0) {
                CoverView(course: course, still: true).frame(height: 104)
                    .overlay(alignment: .bottom) { LinearGradient(colors: [.clear, .black.opacity(0.28)], startPoint: .top, endPoint: .bottom).frame(height: 48) }
                    .overlay(alignment: .topTrailing) {
                        if course.pinned == true { Image(systemName: "pin.fill").deskFont(size: 10).foregroundStyle(.white.opacity(0.9)).padding(10) }
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if let grade { GradeMark(grade: grade, size: 14).padding(.horizontal, 10).padding(.vertical, 4).deskGlass(Capsule()).padding(10) }
                    }
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 7) {
                        Circle().fill(color).frame(width: 8, height: 8)
                        Text(model.courseLabel(course)).font(desk.font(15, .semibold, heading: true)).lineLimit(1)
                    }
                    Text(facts.line).font(desk.font(12.5)).foregroundStyle(facts.overdue > 0 ? desk.danger : desk.muted)
                    if let n = facts.next, let due = n.dueDate {
                        Text("\(n.title), \(Format.due(due, hasTime: n.hasTime))").font(desk.font(12)).foregroundStyle(desk.muted).lineLimit(1)
                    } else { Text(" ").font(desk.font(12)) }
                    if !model.gradesHidden, let grade, grade.series.count > 2 {
                        Sparkline(series: grade.series, color: color, showsEnd: false).frame(height: 22).padding(.top, 2)
                    } else { Color.clear.frame(height: 24) }
                }
                .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 14)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(desk.surface, in: shape)
            .clipShape(shape)
            .overlay(shape.strokeBorder(desk.border.opacity(0.7), lineWidth: 0.75))
            .shadow(color: .black.opacity(hover ? 0.22 : 0.10), radius: hover ? 16 : 8, y: hover ? 8 : 3)
            .scaleEffect(hover ? 1.012 : 1)
            .animation(.snappy(duration: 0.18), value: hover)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .accessibilityLabel("\(model.courseLabel(course)), \(facts.line)\(model.gradesHidden ? "" : grade.map { ", grade \($0.letter)" } ?? "")")
    }
}

/// The head of one course: its cover, its name, what is outstanding, and its grade when shared.
struct CourseHeader: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var course: Course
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
                        Text(facts.line + (facts.next.flatMap { n in n.dueDate.map { " · next: \(n.title), \(Format.due($0, hasTime: n.hasTime))" } } ?? ""))
                            .font(desk.font(13)).foregroundStyle(.white.opacity(0.88)).lineLimit(1)
                    }
                    .padding(.horizontal, 20).padding(.bottom, 14)
                }
                .overlay(alignment: .topTrailing) {
                    HStack(spacing: 8) {
                        Button { model.selectedCourseID = nil } label: { Label("All courses", systemImage: "chevron.left") }
                            .buttonStyle(.plain).font(desk.font(12.5, .medium)).padding(.horizontal, 12).frame(height: 28).deskGlass(Capsule(), interactive: true)
                        Button(action: edit) { Image(systemName: "ellipsis") }
                            .buttonStyle(.plain).frame(width: 34, height: 28).deskGlass(Capsule(), interactive: true).help("Edit Course")
                    }
                    .padding(12)
                }
            if let grade {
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
}

/// Your courses on Today: each a cover with its name and grade; the way back into any course. Covers are the picture of a course,
/// so they are shown at a size you can recognise, and move when pointed at.
struct CoursesGlance: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var body: some View {
        let _ = model.gradesRevision
        let courses = model.sidebarCourses
        if !courses.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle("Courses", trailing: "All", action: { model.selectedCourseID = nil; model.section = .school })
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(courses.prefix(8)) { c in CourseTile(course: c) }
                }
            }
        }
    }
}

/// One course as a small cover: art, name, grade when shared, a dot when something is overdue.
struct CourseTile: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var course: Course
    @State private var hover = false
    var body: some View {
        let facts = CourseFacts(course, model: model)
        let grade = model.grade(for: course)
        let shape = RoundedRectangle(cornerRadius: min(14, desk.cardRadius + 2), style: .continuous)
        Button { model.selectedCourseID = course.id; model.section = .school } label: {
            CoverView(course: course, still: !hover)
                .frame(height: 66)
                .overlay { LinearGradient(colors: [.black.opacity(0.05), .black.opacity(0.62)], startPoint: .top, endPoint: .bottom) }
                .overlay(alignment: .bottomLeading) {
                    Text(model.courseLabel(course)).font(desk.font(12, .semibold)).foregroundStyle(.white).lineLimit(1)
                        .shadow(color: .black.opacity(0.5), radius: 2, y: 1).padding(.horizontal, 9).padding(.bottom, 7)
                }
                .overlay(alignment: .topTrailing) {
                    if let grade { GradeMark(grade: grade, size: 11).padding(.horizontal, 7).padding(.vertical, 2).deskGlass(Capsule()).padding(6) }
                }
                .overlay(alignment: .topLeading) {
                    if facts.overdue > 0 { Circle().fill(desk.danger).frame(width: 9, height: 9).overlay(Circle().strokeBorder(.white.opacity(0.8), lineWidth: 1.5)).padding(8).help("\(facts.overdue) overdue") }
                }
                .clipShape(shape)
                .overlay(shape.strokeBorder(Color(hex: course.colorHex).opacity(hover ? 0.9 : 0.35), lineWidth: hover ? 2 : 1))
                .shadow(color: Color(hex: course.colorHex).opacity(hover ? 0.35 : 0), radius: 10, y: 4)
                .scaleEffect(hover ? 1.03 : 1)
                .animation(.snappy(duration: 0.18), value: hover)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .accessibilityLabel("\(model.courseLabel(course)), \(facts.line)\(model.gradesHidden ? "" : grade.map { ", grade \($0.letter)" } ?? "")")
    }
}
