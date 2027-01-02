import SwiftUI
import NexusCore

struct TaskRow: View {
    @Environment(\.desk) private var desk
    @Environment(AppModel.self) private var model
    var task: TaskItem
    var showProject = true

    var body: some View {
        let today = Calendar.current.startOfDay(for: model.now)
        let isPriority = model.isStarred(task.priorityDay)
        HStack(spacing: 10) {
            CheckButton(done: task.isCompleted, color: Theme.priority(task.priority), label: task.title) { model.toggleTask(task.id) }
            VStack(alignment: .leading, spacing: 3) {
                Text(task.title).strikethrough(task.isCompleted).foregroundStyle(task.isCompleted ? .secondary : .primary).lineLimit(2)
                HStack(spacing: 6) {
                    if let due = task.dueDate {
                        Label(Format.due(due, hasTime: task.hasTime), systemImage: "calendar")
                            .foregroundStyle(task.isCompleted ? Color.secondary : Theme.dueColor(due, hasTime: task.hasTime, overdue: task.isOverdue(now: model.now, calendar: model.schoolCalendar), now: model.now, desk: desk))
                    }
                    if task.recurrence != nil { Image(systemName: "repeat") }
                    if let m = task.estimatedMinutes { Label("\(m)m", systemImage: "timer") }
                    if showProject, let p = model.project(task.projectID) { Chip(p.name, color: Color(hex: p.colorHex)) }
                    if let c = model.course(task.courseID) { HStack(spacing: 4) { Circle().fill(Color(hex: c.colorHex)).frame(width: 6, height: 6); Text(model.courseLabel(c)).lineLimit(1) } }
                    if let a = model.data.assignments.first(where: { $0.id == task.assignmentID }) {
                        Label("for " + a.title, systemImage: "link").lineLimit(1)
                    }
                    if !task.category.isEmpty { Chip(task.category, color: .secondary) }
                    if task.source == .reminders { Image(systemName: "list.bullet.circle").help("From Apple Reminders") }
                }
                .deskFont(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            PrioritizeButton(on: isPriority, title: task.title) { model.star(task: task.id, !isPriority) }
        }
        .hoverRow()
        .rowAction(task.title) { model.editor = .task(task, isNew: false) }
        .contextMenu {
            if !task.isCompleted { Button("Focus on This") { model.focusOn(.task(task.id)) } }
            Button(isPriority ? "Remove from Prioritized" : "Prioritize") { model.star(task: task.id, !isPriority) }
            Menu("Reschedule") {
                ForEach([("Today", 0), ("Tomorrow", 1), ("In 3 Days", 3), ("Next Week", 7)], id: \.0) { name, offset in
                    Button(name) {
                        let day = Calendar.current.date(byAdding: .day, value: offset, to: today)!
                        model.perform("Reschedule") { TaskActions.reschedule(task.id, to: day, in: &$0) }
                    }
                }
                Button("No Date") { model.perform("Reschedule") { TaskActions.reschedule(task.id, to: nil, in: &$0) } }
            }
            Button("Delete", role: .destructive) {
                model.perform("Delete Task", announce: "Deleted “\(task.title)”") { d in
                    if let i = d.tasks.firstIndex(where: { $0.id == task.id }) { d.tasks[i].deletedAt = Date() }
                }
            }
        }
    }
}

/// The star at the end of a row: outlined until it is on. It stays out of the way until the pointer is over the row, except when it is on.
struct PrioritizeButton: View {
    @Environment(\.desk) private var desk
    var on: Bool, title: String, press: () -> Void
    var body: some View {
        Button(action: press) { Image(systemName: on ? "star.fill" : "star").foregroundStyle(on ? AnyShapeStyle(Theme.warm) : AnyShapeStyle(.tertiary)).frame(width: 20, height: 20).contentShape(Rectangle()) }
            .buttonStyle(.plain).help(on ? "Remove from Prioritized" : "Prioritize").accessibilityLabel((on ? "Remove from Prioritized: " : "Prioritize: ") + title)
    }
}

struct AssignmentRow: View {
    @Environment(\.desk) private var desk
    @Environment(AppModel.self) private var model
    var assignment: Assignment
    /// In a selectable list, clicking selects and the list supplies the menu.
    var selectable = false

    var body: some View {
        let course = model.course(assignment.courseID)
        HStack(spacing: 10) {
            CheckButton(done: assignment.isCompleted, color: assignment.priority == .none ? Color(hex: course?.colorHex ?? "#8E8E93") : Theme.priority(assignment.priority), label: assignment.title) {
                model.toggleAssignment(assignment.id)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(assignment.title).strikethrough(assignment.isCompleted)
                    .foregroundStyle(assignment.isCompleted ? .secondary : .primary).lineLimit(2)
                details(course)
                    .deskFont(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            PrioritizeButton(on: model.isStarred(assignment.priorityDay), title: assignment.title) { model.star([assignment.id], !model.isStarred(assignment.priorityDay)) }
            if let link = TextNormalize.webURL(assignment.url), let url = URL(string: link) {
                Link(destination: url) { Image(systemName: "arrow.up.right.square").imageScale(.small) }
                    .foregroundStyle(.secondary).help("Open in browser")
            }
        }
        .hoverRow()
        .modifier(OpenOnClick(assignment: assignment, enabled: !selectable))
    }
}

extension AssignmentRow {
    /// Due date, course and state as one quiet line.
    fileprivate func details(_ course: Course?) -> Text {
        var parts: [Text] = []
        if let due = assignment.dueDate {
            let late = assignment.isOverdue(now: model.now, calendar: model.schoolCalendar)
            parts.append(Text(Format.due(due, hasTime: assignment.hasTime)).foregroundStyle(assignment.isCompleted ? Color.secondary : Theme.dueColor(due, hasTime: assignment.hasTime, overdue: late, now: model.now, desk: desk)))
        }
        if let course {
            let dot = Text(Image(systemName: "circle.fill")).font(.system(size: 6)).baselineOffset(1).foregroundStyle(Color(hex: course.colorHex))
            parts.append(dot + Text(" " + model.courseLabel(course)))
        }
        if assignment.isAssessment { parts.append(Text(assignment.school?.category ?? "Assessment").foregroundStyle(Theme.warm)) }
        let standing = assignment.standing(now: model.now, calendar: model.schoolCalendar)
        if standing == .missing { parts.append(Text("Missing").foregroundStyle(desk.danger)) }
        else if standing == .unknown, assignment.school?.submission == nil { parts.append(Text("Status not known")) }
        else if let words = assignment.school?.handInWords, !assignment.isCompleted, !assignment.isArchived {
            parts.append(Text(words).foregroundStyle(assignment.school?.submission == .submitted ? desk.positive : .secondary))
        }
        if let grade = assignment.school?.score { parts.append(Text(model.gradesHidden ? "Graded" : grade)) }
        if !assignment.conflicts.isEmpty { parts.append(Text("Needs review").foregroundStyle(Theme.warm)) }
        if assignment.isArchived { parts.append(Text("Earlier")) }
        if let updated = assignment.updatedBySyncAt, model.now.timeIntervalSince(updated) < 2 * 86400, !assignment.isArchived {
            parts.append(Text("Updated").foregroundStyle(desk.accent))
        }
        if assignment.missingFromFeed { parts.append(Text("Removed from feed").foregroundStyle(desk.danger)) }
        guard var line = parts.first else { return Text("") }
        for part in parts.dropFirst() { line = line + Text("  ·  ") + part }
        return line
    }
}

private struct OpenOnClick: ViewModifier {
    @Environment(AppModel.self) private var model
    var assignment: Assignment
    var enabled: Bool

    func body(content: Content) -> some View {
        if enabled {
            content
                .rowAction(assignment.title) { model.editor = .assignment(assignment, isNew: false) }
                .contextMenu { AssignmentMenu(ids: [assignment.id]) }
        } else {
            content
        }
    }
}

struct AgendaRow: View {
    @Environment(\.desk) private var desk
    @Environment(AppModel.self) private var model
    var item: AgendaItem
    var showDay = false

    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(item.ink(desk)).frame(width: 4, height: 30)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    if let icon = item.icon { Image(systemName: icon).deskFont(.caption).foregroundStyle(.secondary) }
                    Text(item.title).strikethrough(item.completed).lineLimit(1)
                }
                Text(item.subtitle).deskFont(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if showDay { Text(Format.dueDay(item.start, hasTime: true)) }
                Text(item.allDay ? "All day" : model.schoolTime(item.start)).foregroundStyle(.secondary)
            }
            .deskFont(.caption)
            .monospacedDigit()
        }
        .hoverRow()
        .rowAction { model.open(item) }
    }
}

extension AgendaItem {
    /// Its course's, project's or calendar's color; a to-do of nobody's wears the accent.
    func ink(_ desk: DeskTheme) -> Color { colorHex == Self.plain ? desk.accent : Color(hex: colorHex) }
    /// Deadlines carry a symbol; events are just events.
    var icon: String? {
        switch kind {
        case .assignment: return isAssessment ? "star.square.fill" : "book.closed"
        case .task: return "checkmark.circle"
        case .projectDeadline: return "flag.checkered"
        case .milestone: return "diamond.fill"
        case .workSession: return "timer"
        case .classBlock: return nil
        case .event, .appleEvent: return nil
        }
    }
}
