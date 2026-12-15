import SwiftUI
import NexusCore

struct TasksView: View {
    enum Filter: String, CaseIterable { case open = "Open", today = "Today", upcoming = "Upcoming", overdue = "Overdue", completed = "Completed" }
    enum Sort: String, CaseIterable { case due = "Due date", priority = "Priority", title = "Title", created = "Newest" }

    @Environment(AppModel.self) private var model
    @State private var filter = Filter.open
    @State private var sort = Sort.due
    @State private var query = ""
    @State private var projectID: UUID?
    @State private var includeAssignments = true

    private var tasks: [TaskItem] {
        let cal = Calendar.current
        let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: model.now))!
        let key = TextNormalize.key(query)
        let list = model.data.tasks.filter { t in
            guard t.deletedAt == nil, projectID == nil || t.projectID == projectID else { return false }
            if !key.isEmpty && !TextNormalize.key("\(t.title) \(t.notes) \(t.category)").contains(key) { return false }
            switch filter {
            case .open: return !t.isCompleted
            case .today: return !t.isCompleted && t.dueDate.map { $0 < tomorrow } == true
            case .upcoming: return !t.isCompleted && t.dueDate.map { $0 >= tomorrow } == true
            case .overdue: return t.isOverdue(now: model.now)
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
        let cal = Calendar.current
        let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: model.now))!
        let key = TextNormalize.key(query)
        return model.data.assignments.filter { a in
            guard a.deletedAt == nil else { return false }
            if !key.isEmpty && !TextNormalize.key("\(a.title) \(a.courseName) \(a.details)").contains(key) { return false }
            switch filter {
            case .open: return !a.isCompleted
            case .today: return !a.isCompleted && a.dueDate.map { $0 < tomorrow } == true
            case .upcoming: return !a.isCompleted && a.dueDate.map { $0 >= tomorrow } == true
            case .overdue: return a.isOverdue(now: model.now)
            case .completed: return a.isCompleted
            }
        }
        .sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
    }

    var body: some View {
        let tasks = tasks
        let assignments = assignments
        VStack(spacing: 0) {
            PageHeader(title: "Tasks", subtitle: "\(tasks.count) task\(tasks.count == 1 ? "" : "s")") {
                TextField("Filter", text: $query).textFieldStyle(.roundedBorder).frame(width: 160)
                Button { model.newTask(project: projectID) } label: { Label("New Task", systemImage: "plus") }
                    .buttonStyle(.borderedProminent)
            }
            HStack {
                Picker("Show", selection: $filter) { ForEach(Filter.allCases, id: \.self) { Text($0.rawValue) } }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                Spacer()
                Toggle("Assignments", isOn: $includeAssignments)
                Picker("Project", selection: $projectID) {
                    Text("All projects").tag(UUID?.none)
                    ForEach(model.data.projects) { Text($0.name).tag(UUID?.some($0.id)) }
                }
                .fixedSize()
                Picker("Sort", selection: $sort) { ForEach(Sort.allCases, id: \.self) { Text($0.rawValue) } }.fixedSize()
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 8)

            if tasks.isEmpty && assignments.isEmpty {
                ContentUnavailableView(filter == .completed ? "Nothing completed yet" : "All clear", systemImage: "checkmark.seal",
                                       description: Text(query.isEmpty ? "Press ⌘N to add a task." : "Nothing matches “\(query)”."))
            } else {
                List {
                    if !assignments.isEmpty {
                        SwiftUI.Section("Assignments") { ForEach(assignments) { AssignmentRow(assignment: $0) } }
                    }
                    if !tasks.isEmpty {
                        SwiftUI.Section("Tasks") { ForEach(tasks) { TaskRow(task: $0) } }
                    }
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
            }
        }
    }
}
