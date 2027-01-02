import SwiftUI
import NexusCore

struct ProjectsView: View {
    @Environment(\.desk) private var desk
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
                    .buttonStyle(MainPill())
            }
            if projects.isEmpty {
                DeskEmpty(icon: "square.stack.3d.up", title: "No projects yet",
                          detail: "Group tasks, milestones and notes around anything: code, robotics, school or a personal goal.",
                          action: "New Project") { model.editor = .project(Project(name: ""), isNew: true) }
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: CGFloat(desk.style.cardMin) + 10, maximum: 460), spacing: 20, alignment: .top)], spacing: 20) {
                        ForEach(projects) { card($0) }
                    }
                    .pageInset().padding(.bottom, 32)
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
                    Image(systemName: p.icon).deskFont(.title2).foregroundStyle(color)
                    Spacer()
                    if p.archived { Chip("Archived", color: .secondary) }
                    else if let d = p.deadline { Chip(Format.dueDay(d, hasTime: false), color: color) }
                }
                .frame(height: 24)      // with a date or without, the cards of a row are equally tall
                Text(p.name).font(desk.font(15, .semibold, heading: true)).foregroundStyle(desk.text).lineLimit(1)
                // Nothing is said about what is missing: no placeholder description, no "0 open tasks" for a project with no work.
                if !p.details.isEmpty { Text(p.details).font(desk.font(12)).foregroundStyle(desk.muted).lineLimit(2) }
                ProgressView(value: fraction ?? 0).tint(color)
                Text(fraction == nil ? "No tasks yet" : "\(open) open task\(open == 1 ? "" : "s") · \(fraction!.formatted(.percent.precision(.fractionLength(0))))")
                    .font(desk.font(11.5)).foregroundStyle(desk.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .deskSurface(padding: 16)
            .overlay(alignment: .leading) { if desk.style.panel == .card { Capsule().fill(color).frame(width: 3).padding(.vertical, 12) } }
            .opacity(p.archived ? 0.6 : 1)
        }
        .buttonStyle(.plain)
    }
}

struct ProjectDetailView: View {
    @Environment(\.desk) private var desk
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
                    Image(systemName: project.icon).deskFont(.largeTitle).foregroundStyle(color)
                    VStack(alignment: .leading) {
                        Text(project.name).font(desk.font(26, heading: true)).foregroundStyle(desk.text)
                        if !project.details.isEmpty { Text(project.details).font(desk.font(13)).foregroundStyle(desk.muted) }
                    }
                    Spacer()
                    Button("Edit") { model.editor = .project(project, isNew: false) }
                    Button("Delete", role: .destructive) { confirmDelete = true }
                }
                HStack(spacing: 12) {
                    ProgressView(value: fraction ?? 0).tint(color)
                    Text(fraction.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "No work yet").monospacedDigit()
                    if let d = project.deadline { Chip("Due \(Format.dueDay(d, hasTime: false))", color: color) }
                }
                HStack(alignment: .top, spacing: 16) {
                    VStack(spacing: 16) {
                        Card(title: "Tasks", count: open.count, tint: color) {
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
                        Card(title: "Milestones", tint: color) {
                            ForEach(project.milestones.sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }) { m in
                                milestoneRow(m, color)
                            }
                            TextField("Add a milestone (dates like “friday” work)", text: $newMilestone)
                                .textFieldStyle(.roundedBorder)
                                .onSubmit { addMilestone() }
                        }
                        Card(title: "Notes", tint: color) {
                            TextEditor(text: $notes).deskFont(.body).frame(minHeight: 120).scrollContentBackground(.hidden)
                                .overlay(RoundedRectangle(cornerRadius: CGFloat(desk.style.controlCorner)).strokeBorder(desk.border))
                            ForEach(linkedNotes) { n in
                                Label(n.title, systemImage: "note.text").hoverRow().rowAction { model.editor = .note(n, isNew: false) }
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
        change { $0.milestones.append(Milestone(title: parsed.title, dueDate: parsed.due.map { parsed.hasTime ? DueDate.dateOnly(picked: $0) : $0 })) }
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
            if let d = m.dueDate { Text(Format.dueDay(d, hasTime: false)).deskFont(.caption).foregroundStyle(.secondary) }
            Menu {
                Button("Set Date to Today") { setDate(m, DueDate.dateOnly(picked: Date())) }
                Button("Push Back One Week") { let day = m.dueDate.map { Format.dueDate($0, hasTime: false) } ?? LocalDate(Date(), zone: .current)
                    setDate(m, DueDate.dateOnly(day.adding(days: 7))) }
                Button("Remove Date") { setDate(m, nil) }
                Button("Delete Milestone", role: .destructive) { change { $0.milestones.removeAll { $0.id == m.id } } }
            } label: { Image(systemName: "ellipsis") }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Milestone options").accessibilityLabel("Options for \(m.title)")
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
