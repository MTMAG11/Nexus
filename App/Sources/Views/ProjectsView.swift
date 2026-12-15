import SwiftUI
import NexusCore

struct ProjectsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let id = model.selectedProjectID, let project = model.project(id) {
            ProjectDetailView(project: project)
        } else {
            overview
        }
    }

    private var overview: some View {
        let projects = model.data.projects.sorted { ($0.archived ? 1 : 0, $0.createdAt) < ($1.archived ? 1 : 0, $1.createdAt) }
        return VStack(spacing: 0) {
            PageHeader(title: "Projects", subtitle: "\(projects.filter { !$0.archived }.count) active") {
                Button { model.editor = .project(Project(name: ""), isNew: true) } label: { Label("New Project", systemImage: "plus") }
                    .buttonStyle(.borderedProminent)
            }
            if projects.isEmpty {
                ContentUnavailableView("No projects yet", systemImage: "square.stack.3d.up",
                                       description: Text("Group tasks, milestones and notes around anything: code, robotics, school or a personal goal."))
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 14)], spacing: 14) {
                        ForEach(projects) { card($0) }
                    }
                    .padding(24)
                }
            }
        }
    }

    private func card(_ p: Project) -> some View {
        let color = Color(hex: p.colorHex)
        let fraction = ProjectProgress.fraction(of: p, tasks: model.data.tasks)
        let open = model.data.tasks.filter { $0.projectID == p.id && $0.deletedAt == nil && !$0.isCompleted }.count
        return Button { withAnimation { model.selectedProjectID = p.id } } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: p.icon).font(.title2).foregroundStyle(color)
                    Spacer()
                    if p.archived { Chip("Archived", color: .secondary) }
                    else if let d = p.deadline { Chip(Format.day(d), color: color, icon: "flag.fill") }
                }
                Text(p.name).font(.headline).lineLimit(1)
                Text(p.details.isEmpty ? "No description" : p.details).font(.callout).foregroundStyle(.secondary).lineLimit(2, reservesSpace: true)
                ProgressView(value: fraction ?? 0).tint(color)
                Text("\(open) open task\(open == 1 ? "" : "s")" + (fraction.map { " · \($0.formatted(.percent.precision(.fractionLength(0))))" } ?? ""))
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(16)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: Theme.cardRadius))
            .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius).strokeBorder(color.opacity(0.3)))
            .opacity(p.archived ? 0.6 : 1)
        }
        .buttonStyle(.plain)
    }
}

struct ProjectDetailView: View {
    @Environment(AppModel.self) private var model
    var project: Project
    @State private var newTask = ""
    @State private var newMilestone = ""
    @State private var notes = ""
    @State private var confirmDelete = false

    var body: some View {
        let color = Color(hex: project.colorHex)
        let tasks = model.data.tasks.filter { $0.projectID == project.id && $0.deletedAt == nil }
        let open = tasks.filter { !$0.isCompleted }.sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
        let done = tasks.filter(\.isCompleted)
        let linkedNotes = model.data.notes.filter { $0.projectID == project.id }
        let fraction = ProjectProgress.fraction(of: project, tasks: model.data.tasks)

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Button { withAnimation { model.selectedProjectID = nil } } label: { Label("All Projects", systemImage: "chevron.left") }
                    .buttonStyle(.link)
                HStack(spacing: 12) {
                    Image(systemName: project.icon).font(.largeTitle).foregroundStyle(color)
                    VStack(alignment: .leading) {
                        Text(project.name).font(.system(size: 26, weight: .bold, design: .rounded))
                        if !project.details.isEmpty { Text(project.details).foregroundStyle(.secondary) }
                    }
                    Spacer()
                    Button("Edit") { model.editor = .project(project, isNew: false) }
                    Button("Delete", role: .destructive) { confirmDelete = true }
                }
                HStack(spacing: 12) {
                    ProgressView(value: fraction ?? 0).tint(color)
                    Text(fraction.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "No work yet").monospacedDigit()
                    if let d = project.deadline { Chip("Due \(Format.day(d))", color: color, icon: "flag.fill") }
                }
                HStack(alignment: .top, spacing: 16) {
                    VStack(spacing: 16) {
                        Card(title: "Tasks", icon: "checklist", count: open.count, tint: color) {
                            ForEach(open) { TaskRow(task: $0, showProject: false) }
                            TextField("Add a task and press Return", text: $newTask)
                                .textFieldStyle(.roundedBorder)
                                .onSubmit { addTask() }
                            if !done.isEmpty {
                                DisclosureGroup("Completed (\(done.count))") { ForEach(done) { TaskRow(task: $0, showProject: false) } }
                            }
                        }
                    }
                    VStack(spacing: 16) {
                        Card(title: "Milestones", icon: "diamond.fill", tint: color) {
                            ForEach(project.milestones.sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }) { m in
                                milestoneRow(m, color)
                            }
                            TextField("Add a milestone (dates like “friday” work)", text: $newMilestone)
                                .textFieldStyle(.roundedBorder)
                                .onSubmit { addMilestone() }
                        }
                        Card(title: "Notes", icon: "note.text", tint: color) {
                            TextEditor(text: $notes).font(.body).frame(minHeight: 120).scrollContentBackground(.hidden)
                                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.primary.opacity(0.1)))
                            ForEach(linkedNotes) { n in
                                Label(n.title, systemImage: "note.text").hoverRow().onTapGesture { model.editor = .note(n, isNew: false) }
                            }
                        }
                        Hint("Created \(Format.stamp(project.createdAt)) · changed \(Format.stamp(project.modifiedAt))")
                    }
                }
            }
            .padding(24)
        }
        .id(project.id)
        .onAppear { notes = project.notes }
        .onDisappear { saveNotes() }
        .task(id: notes) {
            try? await Task.sleep(nanoseconds: 800_000_000)
            if !Task.isCancelled { saveNotes() }
        }
        .confirmationDialog("Delete “\(project.name)”?", isPresented: $confirmDelete) {
            Button("Delete Project", role: .destructive) { delete() }
        } message: {
            Text("Its tasks and notes are kept, without a project. Milestones and project notes are removed.")
        }
    }

    private func change(_ body: @escaping (inout Project) -> Void) {
        model.perform("Edit Project") { data in
            if let i = data.projects.firstIndex(where: { $0.id == project.id }) { body(&data.projects[i]) }
        }
    }

    private func saveNotes() {
        if model.project(project.id).map({ $0.notes != notes }) == true { change { $0.notes = notes } }
    }

    private func addTask() {
        guard !newTask.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        model.perform("Add Task") { data in
            if let id = QuickCaptureParser.add(newTask, to: &data), let i = data.tasks.firstIndex(where: { $0.id == id }) {
                data.tasks[i].projectID = project.id
            }
        }
        newTask = ""
    }

    private func addMilestone() {
        let parsed = QuickCaptureParser.parse(newMilestone)
        guard !parsed.title.isEmpty else { return }
        change { $0.milestones.append(Milestone(title: parsed.title, dueDate: parsed.due)) }
        newMilestone = ""
    }

    private func milestoneRow(_ m: Milestone, _ color: Color) -> some View {
        HStack {
            CheckButton(done: m.completedAt != nil, color: color, label: m.title) {
                change { p in
                    if let i = p.milestones.firstIndex(where: { $0.id == m.id }) { p.milestones[i].completedAt = m.completedAt == nil ? Date() : nil }
                }
            }
            Text(m.title).strikethrough(m.completedAt != nil)
            Spacer()
            if let d = m.dueDate { Text(Format.day(d)).font(.caption).foregroundStyle(.secondary) }
            Menu {
                Button("Set Date to Today") { setDate(m, Calendar.current.startOfDay(for: Date())) }
                Button("Push Back One Week") { setDate(m, Calendar.current.date(byAdding: .day, value: 7, to: m.dueDate ?? Calendar.current.startOfDay(for: Date()))) }
                Button("Remove Date") { setDate(m, nil) }
                Button("Delete Milestone", role: .destructive) { change { $0.milestones.removeAll { $0.id == m.id } } }
            } label: { Image(systemName: "ellipsis") }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        }
        .hoverRow()
    }

    private func setDate(_ m: Milestone, _ date: Date?) {
        change { p in if let i = p.milestones.firstIndex(where: { $0.id == m.id }) { p.milestones[i].dueDate = date } }
    }

    private func delete() {
        model.selectedProjectID = nil
        model.perform("Delete Project", announce: "Deleted “\(project.name)”") { data in
            data.projects.removeAll { $0.id == project.id }
            for i in data.tasks.indices where data.tasks[i].projectID == project.id { data.tasks[i].projectID = nil }
            for i in data.notes.indices where data.notes[i].projectID == project.id { data.notes[i].projectID = nil }
        }
    }
}
