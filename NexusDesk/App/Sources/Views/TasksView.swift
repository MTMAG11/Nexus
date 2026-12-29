import SwiftUI
import NexusCore

struct TasksView: View {
    enum Filter: String, CaseIterable { case open = "Open", today = "Today", upcoming = "Upcoming", overdue = "Overdue", completed = "Completed" }
    enum Sort: String, CaseIterable { case due = "Due date", priority = "Priority", title = "Title", created = "Newest" }

    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @State private var filter = Filter.open
    @State private var sort = Sort.due
    @State private var query = ""
    @State private var projectID: UUID?
    @State private var includeAssignments = true

    private var tasks: [TaskItem] {
        let key = TextNormalize.key(query)
        let list = model.data.tasks.filter { t in
            guard t.deletedAt == nil, projectID == nil || t.projectID == projectID else { return false }
            if !key.isEmpty && !TextNormalize.key("\(t.title) \(t.notes) \(t.category)").contains(key) { return false }
            switch filter {
            case .open: return !t.isCompleted
            case .today: return !t.isCompleted && t.dueDate.map { Format.dueDate($0, hasTime: t.hasTime) <= model.schoolToday } == true
            case .upcoming: return !t.isCompleted && t.dueDate.map { Format.dueDate($0, hasTime: t.hasTime) > model.schoolToday } == true
            case .overdue: return t.isOverdue(now: model.now, calendar: model.schoolCalendar)
            case .completed: return t.isCompleted
            }
        }
        if filter == .completed { return list.sorted { $0.completedAt! > $1.completedAt! } }
        switch sort {
        case .due: return list.sorted { ($0.dueDate ?? .distantFuture, $1.priority) < ($1.dueDate ?? .distantFuture, $0.priority) }
        case .priority: return list.sorted { ($1.priority, $0.dueDate ?? .distantFuture) < ($0.priority, $1.dueDate ?? .distantFuture) }
        case .title: return list.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .created: return list.sorted { $0.createdAt > $1.createdAt }
        }
    }

    private var assignments: [Assignment] {
        guard includeAssignments, projectID == nil else { return [] }
        let key = TextNormalize.key(query)
        return model.data.assignments.filter { a in
            guard a.deletedAt == nil else { return false }
            if !key.isEmpty && !TextNormalize.key("\(a.title) \(a.courseName) \(a.details)").contains(key) { return false }
            switch filter {
            case .open: return a.isOpen
            case .today: return a.isOpen && a.dueDate.map { Format.dueDate($0, hasTime: a.hasTime) <= model.schoolToday } == true
            case .upcoming: return a.isOpen && a.dueDate.map { Format.dueDate($0, hasTime: a.hasTime) > model.schoolToday } == true
            case .overdue: return a.isOverdue(now: model.now, calendar: model.schoolCalendar)
            case .completed: return a.isCompleted
            }
        }
        .sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
    }

    private enum Entry: Identifiable {
        case task(TaskItem), work(Assignment)
        var id: UUID { switch self { case .task(let t): return t.id; case .work(let a): return a.id } }
        var due: Date? { switch self { case .task(let t): return t.dueDate; case .work(let a): return a.dueDate } }
        var hasTime: Bool { switch self { case .task(let t): return t.hasTime; case .work(let a): return a.hasTime } }
        var done: Bool { switch self { case .task(let t): return t.isCompleted; case .work(let a): return a.isCompleted } }
    }

    /// When an entry is due, in words a person uses: the groups of the list.
    private func bucket(_ e: Entry) -> (rank: Int, title: String) {
        switch e {
        case .task(let t): if !t.isCompleted, model.isStarred(t.priorityDay) { return (-1, "Prioritized") }
        case .work(let a): if model.isStarred(a.priorityDay), ![.settled, .done].contains(a.standing(now: model.now, calendar: model.schoolCalendar)) { return (-1, "Prioritized") }
        }
        if case .work(let a) = e { switch a.standing(now: model.now, calendar: model.schoolCalendar) { case .missing, .overdue: return (0, "Overdue"); case .unknown: return (7, "Check status"); case .settled: return (8, "Handed in"); case .open, .done: break } }
        guard let due = e.due else { return (6, "No date") }
        let overdue: Bool = { switch e { case .task(let t): return t.isOverdue(now: model.now, calendar: model.schoolCalendar); case .work(let a): return a.isOverdue(now: model.now, calendar: model.schoolCalendar) } }()
        if overdue { return (0, "Overdue") }
        let days = model.schoolToday.days(until: Format.dueDate(due, hasTime: e.hasTime))
        if days <= 0 { return (1, "Today") }
        if days == 1 { return (2, "Tomorrow") }
        if days < 7 { return (3, "This week") }
        if days < 14 { return (4, "Next week") }
        return (5, "Later")
    }

    var body: some View {
        let tasks = tasks
        let assignments = assignments
        let entries: [Entry] = (assignments.map(Entry.work) + tasks.map(Entry.task)).sorted {
            sort == .due || filter == .completed ? ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) : false
        }
        let grouped: [(String, [Entry])] = {
            if filter == .completed || sort != .due { return [(filter == .completed ? "Completed" : "Tasks", entries)] }
            return Dictionary(grouping: entries, by: { bucket($0).rank }).sorted { $0.key < $1.key }.map { (bucket($0.value[0]).title, $0.value) }
        }()
        VStack(spacing: 0) {
            PageHeader(title: "Tasks", subtitle: entries.isEmpty ? "" : "\(entries.count) \(filter == .completed ? "done" : "open")") {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Filter", text: $query).textFieldStyle(.plain).frame(width: 140)
                }
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(desk.surface, in: RoundedRectangle(cornerRadius: max(5, desk.radius), style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: max(5, desk.radius), style: .continuous).strokeBorder(desk.border.opacity(0.8)))
                Menu {
                    Toggle("Include assignments", isOn: $includeAssignments)
                    Picker("Project", selection: $projectID) {
                        Text("All projects").tag(UUID?.none)
                        ForEach(model.data.projects) { Text($0.name).tag(UUID?.some($0.id)) }
                    }
                    Picker("Sort by", selection: $sort) { ForEach(Sort.allCases, id: \.self) { Text($0.rawValue) } }
                } label: { Label("View", systemImage: "line.3.horizontal.decrease") }
                    .menuStyle(.borderlessButton).fixedSize()
                Button { model.newTask(project: projectID) } label: { Label("New Task", systemImage: "plus") }
                    .buttonStyle(.borderedProminent)
            }
            Picker("Show", selection: $filter) { ForEach(Filter.allCases, id: \.self) { Text($0.rawValue) } }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                .padding(.horizontal, 24).padding(.bottom, 12)
                .frame(maxWidth: .infinity, alignment: .leading)

            if entries.isEmpty {
                ScrollView {
                    DeskEmpty(icon: filter == .completed ? "checkmark.seal" : "sun.max", title: filter == .completed ? "Nothing completed yet" : query.isEmpty ? "All clear" : "No matches",
                              detail: query.isEmpty ? (filter == .open ? "Nothing is waiting. Add something, or enjoy it." : "Nothing here right now.") : "Nothing matches “\(query)”.",
                              action: query.isEmpty && filter != .completed ? "New Task" : nil) { model.newTask(project: projectID) }
                        .padding(.top, 40)
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(grouped, id: \.0) { title, items in
                            Card(title: title, count: items.count) {
                                ForEach(items) { e in
                                    switch e {
                                    case .task(let t): TaskRow(task: t)
                                    case .work(let a): AssignmentRow(assignment: a)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 24).padding(.bottom, 24)
                }
            }
        }
        .frame(maxWidth: 980)
        .frame(maxWidth: .infinity)
    }
}
