import SwiftUI
import NexusCore

struct TaskRow: View {
    @Environment(AppModel.self) private var model
    var task: TaskItem
    var showProject = true

    var body: some View {
        let today = Calendar.current.startOfDay(for: model.now)
        let isPriority = task.priorityDay.map { Calendar.current.isDate($0, inSameDayAs: today) } ?? false
        HStack(spacing: 10) {
            CheckButton(done: task.isCompleted, color: Theme.priority(task.priority), label: task.title) { model.toggleTask(task.id) }
            VStack(alignment: .leading, spacing: 3) {
                Text(task.title).strikethrough(task.isCompleted).foregroundStyle(task.isCompleted ? .secondary : .primary).lineLimit(2)
                HStack(spacing: 6) {
                    if let due = task.dueDate {
                        Label(Format.due(due, hasTime: task.hasTime), systemImage: "calendar")
                            .foregroundStyle(task.isOverdue(now: model.now) ? Color.red : .secondary)
                    }
                    if task.recurrence != nil { Image(systemName: "repeat") }
                    if let m = task.estimatedMinutes { Label("\(m)m", systemImage: "timer") }
                    if showProject, let p = model.project(task.projectID) { Chip(p.name, color: Color(hex: p.colorHex), icon: p.icon) }
                    if let c = model.course(task.courseID) { Chip(c.name, color: Color(hex: c.colorHex)) }
                    if !task.category.isEmpty { Chip(task.category, color: .secondary) }
                    if task.source == .reminders { Image(systemName: "list.bullet.circle").help("From Apple Reminders") }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if isPriority { Image(systemName: "star.fill").foregroundStyle(Theme.warm).help("Priority for today") }
        }
        .hoverRow()
        .onTapGesture { model.editor = .task(task, isNew: false) }
        .contextMenu {
            Button(isPriority ? "Remove from Today's Priorities" : "Make a Priority for Today") {
                model.edit { d in if let i = d.tasks.firstIndex(where: { $0.id == task.id }) { d.tasks[i].priorityDay = isPriority ? nil : today } }
            }
            Menu("Reschedule") {
                ForEach([("Today", 0), ("Tomorrow", 1), ("In 3 Days", 3), ("Next Week", 7)], id: \.0) { name, offset in
                    Button(name) {
                        let day = Calendar.current.date(byAdding: .day, value: offset, to: today)!
                        model.edit { TaskActions.reschedule(task.id, to: day, in: &$0) }
                    }
                }
                Button("No Date") { model.edit { TaskActions.reschedule(task.id, to: nil, in: &$0) } }
            }
            Button("Delete", role: .destructive) {
                model.edit { d in if let i = d.tasks.firstIndex(where: { $0.id == task.id }) { d.tasks[i].deletedAt = Date() } }
            }
        }
    }
}

struct AssignmentRow: View {
    @Environment(AppModel.self) private var model
    var assignment: Assignment

    var body: some View {
        let today = Calendar.current.startOfDay(for: model.now)
        let isPriority = assignment.priorityDay.map { Calendar.current.isDate($0, inSameDayAs: today) } ?? false
        let course = model.course(assignment.courseID)
        HStack(spacing: 10) {
            CheckButton(done: assignment.isCompleted, color: Theme.priority(assignment.priority), label: assignment.title) {
                model.toggleAssignment(assignment.id)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Image(systemName: "book.closed.fill").font(.caption).foregroundStyle(Color(hex: course?.colorHex ?? "#5B5BD6"))
                    Text(assignment.title).strikethrough(assignment.isCompleted)
                        .foregroundStyle(assignment.isCompleted ? .secondary : .primary).lineLimit(2)
                }
                HStack(spacing: 6) {
                    if let due = assignment.dueDate {
                        Text(Format.due(due, hasTime: assignment.hasTime))
                            .foregroundStyle(assignment.isOverdue(now: model.now) ? Color.red : .secondary)
                    }
                    if let course { Chip(course.name, color: Color(hex: course.colorHex)) }
                    if !assignment.conflicts.isEmpty { Chip("Needs review", color: Theme.warm, icon: "exclamationmark.triangle.fill") }
                    if assignment.isArchived { Chip("Earlier", color: .gray, icon: "clock.arrow.circlepath") }
                    if assignment.missingFromFeed { Chip("Removed from feed", color: .red, icon: "minus.circle") }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if isPriority { Image(systemName: "star.fill").foregroundStyle(Theme.warm) }
            if let link = TextNormalize.webURL(assignment.url), let url = URL(string: link) {
                Link(destination: url) { Image(systemName: "arrow.up.right.square") }.help("Open in browser")
            }
        }
        .hoverRow()
        .onTapGesture { model.editor = .assignment(assignment, isNew: false) }
        .contextMenu {
            if assignment.isArchived { Button("Move to Open") { model.reopenAssignment(assignment.id) } }
            Button(isPriority ? "Remove from Today's Priorities" : "Make a Priority for Today") {
                model.edit { d in if let i = d.assignments.firstIndex(where: { $0.id == assignment.id }) { d.assignments[i].priorityDay = isPriority ? nil : today } }
            }
            if assignment.icalUID != nil && assignment.source(.browserExtension) == nil {
                Button("This Is an Event, Not an Assignment") {
                    model.edit { FeedImporter.reclassifyAsEvent(assignmentID: assignment.id, in: &$0) }
                }
            }
            Menu("Merge a Duplicate Into This") {
                ForEach(model.data.assignments.filter { $0.id != assignment.id && $0.deletedAt == nil }
                    .sorted { abs(($0.dueDate ?? .distantFuture).timeIntervalSince(assignment.dueDate ?? model.now))
                        < abs(($1.dueDate ?? .distantFuture).timeIntervalSince(assignment.dueDate ?? model.now)) }
                    .prefix(12)) { other in
                    Button("\(other.title)\(other.dueDate.map { " — " + Format.day($0) } ?? "")") {
                        model.edit { AssignmentActions.merge(other.id, into: assignment.id, in: &$0) }
                    }
                }
            }
            Button("Delete", role: .destructive) {
                model.edit { d in if let i = d.assignments.firstIndex(where: { $0.id == assignment.id }) { d.assignments[i].deletedAt = Date() } }
            }
        }
    }
}

struct AgendaRow: View {
    @Environment(AppModel.self) private var model
    var item: AgendaItem
    var showDay = false

    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(Color(hex: item.colorHex)).frame(width: 4, height: 30)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    if let icon = item.icon { Image(systemName: icon).font(.caption).foregroundStyle(Color(hex: item.colorHex)) }
                    Text(item.title).strikethrough(item.completed).lineLimit(1)
                }
                Text(item.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if showDay { Text(Format.day(item.start)) }
                Text(item.allDay ? "All day" : Format.time(item.start)).foregroundStyle(.secondary)
            }
            .font(.caption)
            .monospacedDigit()
        }
        .hoverRow()
        .onTapGesture { model.open(item) }
    }
}

extension AgendaItem {
    /// Deadlines carry a symbol; events are just events.
    var icon: String? {
        switch kind {
        case .assignment: return "book.closed.fill"
        case .task: return "checkmark.circle"
        case .projectDeadline: return "flag.checkered"
        case .milestone: return "diamond.fill"
        case .event, .appleEvent: return nil
        }
    }
}
