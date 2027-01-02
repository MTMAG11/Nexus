import SwiftUI
import NexusCore

/// Where the plans of one's own lead: the list, a project, a note.
enum PlanPlace: Hashable { case all, project(UUID), note(UUID) }

struct PlanDestination: View {
    var place: PlanPlace
    var body: some View { switch place { case .all: ProjectsScreen(); case .project(let id): ProjectScreen(id: id); case .note(let id): NoteScreen(id: id) } }
}

/// Projects and notes, the same ones as on the Mac.
struct ProjectsScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var naming = false
    @State private var name = ""
    @State private var goes: PlanPlace?
    var body: some View {
        let all = model.data.projects.sorted { ($0.archived ? 1 : 0, $0.createdAt) < ($1.archived ? 1 : 0, $1.createdAt) }, notes = model.data.notes.filter { n in n.projectID == nil || !all.contains { $0.id == n.projectID } }.sorted { $0.modifiedAt > $1.modifiedAt }
        List {
            Section { PageHead(name: "Projects", fact: all.isEmpty ? "" : "\(all.filter { !$0.archived }.count) going on") }.listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 0, trailing: 0)).listRowSeparator(.hidden)
            if !all.isEmpty { Section { ForEach(all) { p in NavigationLink(value: PlanPlace.project(p.id)) { row(p) }.accessibilityIdentifier("project-\(p.name)") } } header: { SectionTitle(text: "Projects") }.textCase(nil).listRowBackground(look.panel).listRowSeparatorTint(look.line) }
            if !notes.isEmpty { Section { ForEach(notes) { NoteRow(note: $0) } } header: { SectionTitle(text: "Notes") }.textCase(nil).listRowBackground(look.panel).listRowSeparatorTint(look.line) }
        }
        .listStyle(.insetGrouped).screen(look).overlay { if all.isEmpty, notes.isEmpty { EmptyNote(symbol: "folder", title: "No projects yet", text: "Keep the tasks, steps and notes of something bigger together.", action: ("New project", { naming = true })) } }
        .named("Projects", showsInBar: false)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Menu { Button("New project", systemImage: "folder.badge.plus") { naming = true }; Button("New note", systemImage: "square.and.pencil") { note() } } label: { Image(systemName: "plus") }.accessibilityLabel("New project or note").accessibilityIdentifier("new-plan") } }
        .alert("New project", isPresented: $naming) { TextField("Name", text: $name).accessibilityIdentifier("project-name"); Button("Cancel", role: .cancel) { name = "" }; Button("Add") { project() } }
        .navigationDestination(item: $goes) { PlanDestination(place: $0) }
    }
    private func row(_ p: Project) -> some View {
        let done = ProjectProgress.fraction(of: p, tasks: model.data.tasks)
        return HStack(spacing: 12) {
            Image(systemName: p.icon).foregroundStyle(look.course(p.colorHex)).frame(width: 26)
            VStack(alignment: .leading, spacing: 5) {
                HStack { Text(p.name).foregroundStyle(p.archived ? look.quiet : look.ink); Spacer(); if p.archived { Text("Archived").font(.footnote).foregroundStyle(look.quiet) } else if let d = p.deadline { Text(model.clock.text(DueDate.day(d, hasTime: false, calendar: model.calendar), .dateTime.month().day())).font(.footnote).monospacedDigit().foregroundStyle(look.quiet) } }
                if let done { ProgressView(value: done).tint(look.course(p.colorHex)).accessibilityLabel("\(Int(done * 100)) percent done") }
            }
        }
        .frame(minHeight: 40).accessibilityElement(children: .combine)
    }
    private func project() {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines); name = ""; guard !n.isEmpty else { return }
        var p = Project(name: n); p.colorHex = Palette.color(for: n); p.createdAt = model.now; p.modifiedAt = model.now
        if model.change("Added", { $0.projects.append(p) }) { goes = .project(p.id) }
    }
    private func note() { var n = Note(title: ""); n.createdAt = model.now; n.modifiedAt = model.now; if model.change(nil, { $0.notes.append(n) }) { goes = .note(n.id) } }
}

struct NoteRow: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var note: Note
    var body: some View {
        NavigationLink(value: PlanPlace.note(note.id)) { VStack(alignment: .leading, spacing: 2) { Text(note.title.isEmpty ? "Untitled" : note.title).foregroundStyle(look.ink); if !note.body.isEmpty { Text(note.body.replacingOccurrences(of: "\n", with: " ")).font(.footnote).foregroundStyle(look.quiet).lineLimit(1) } }.frame(minHeight: 40, alignment: .leading) }
            .accessibilityIdentifier("note-\(note.title)")
            .swipeActions { Button("Delete", systemImage: "trash", role: .destructive) { model.change("Deleted") { $0.notes.removeAll { $0.id == note.id } } } }
    }
}

struct ProjectScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    @State private var adding = false
    @State private var editing = false
    @State private var asking = false
    @State private var step = ""
    @State private var goes: PlanPlace?
    var id: UUID
    var body: some View {
        if let p = model.data.projects.first(where: { $0.id == id }) {
            let color = look.course(p.colorHex), tasks = model.data.tasks.filter { $0.projectID == id && $0.deletedAt == nil }.sorted { ($0.isCompleted ? 1 : 0, $0.dueDate ?? .distantFuture) < ($1.isCompleted ? 1 : 0, $1.dueDate ?? .distantFuture) }
            List {
                if !p.details.isEmpty || p.deadline != nil || ProjectProgress.fraction(of: p, tasks: tasks) != nil {
                    Section { VStack(alignment: .leading, spacing: 8) {
                        if !p.details.isEmpty { Text(p.details) }
                        if let d = p.deadline { Text("Due " + model.clock.text(DueDate.day(d, hasTime: false, calendar: model.calendar), .dateTime.weekday(.wide).month(.wide).day())).font(.subheadline).foregroundStyle(look.quiet) }
                        if let f = ProjectProgress.fraction(of: p, tasks: tasks) { ProgressView(value: f).tint(color).accessibilityLabel("\(Int(f * 100)) percent done") }
                    }.padding(.vertical, 4) }.listRowBackground(look.panel)
                }
                Section {
                    ForEach(tasks) { t in if let e = model.entry(.task(t.id)) { WorkRow(entry: e, showsCourse: t.courseID != nil).listRowInsets(EdgeInsets()) } }
                    Button("Add a task", systemImage: "plus") { adding = true }.foregroundStyle(look.accent).accessibilityIdentifier("project-task")
                } header: { SectionTitle(text: "Tasks") }.textCase(nil).listRowBackground(look.panel).listRowSeparatorTint(look.line)
                Section {
                    ForEach(p.milestones.sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }) { m in
                        HStack(spacing: 2) {
                            Tick(done: m.completedAt != nil, color: color) { change { q in if let i = q.milestones.firstIndex(where: { $0.id == m.id }) { q.milestones[i].completedAt = m.completedAt == nil ? model.now : nil } } }.accessibilityLabel("\(m.completedAt == nil ? "Mark done" : "Mark not done"): \(m.title)").accessibilityIdentifier("step-\(m.title)")
                            Text(m.title).strikethrough(m.completedAt != nil).foregroundStyle(m.completedAt == nil ? look.ink : look.quiet); Spacer()
                            if let d = m.dueDate { Text(model.clock.text(DueDate.day(d, hasTime: false, calendar: model.calendar), .dateTime.month().day())).font(.footnote).monospacedDigit().foregroundStyle(look.quiet) }
                        }
                        .padding(.trailing, 14).padding(.leading, 4).listRowInsets(EdgeInsets()).swipeActions { Button("Delete", systemImage: "trash", role: .destructive) { change("Deleted") { $0.milestones.removeAll { $0.id == m.id } } } }
                    }
                    TextField("Add a step, like “Frame friday”", text: $step).submitLabel(.done).onSubmit(addStep).accessibilityLabel("New step").accessibilityIdentifier("new-step")
                } header: { SectionTitle(text: "Milestones") }.textCase(nil).listRowBackground(look.panel).listRowSeparatorTint(look.line)
                Section {
                    if !p.notes.isEmpty { Text(p.notes).textSelection(.enabled) }
                    ForEach(model.data.notes.filter { $0.projectID == id }) { NoteRow(note: $0) }
                    Button("Add a note", systemImage: "plus") { var n = Note(title: ""); n.projectID = id; n.createdAt = model.now; n.modifiedAt = model.now; if model.change(nil, { $0.notes.append(n) }) { goes = .note(n.id) } }.foregroundStyle(look.accent)
                } header: { SectionTitle(text: "Notes") }.textCase(nil).listRowBackground(look.panel).listRowSeparatorTint(look.line)
            }
            .listStyle(.insetGrouped).screen(look).navigationTitle(p.name).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Menu { Button("Edit", systemImage: "pencil") { editing = true }; Button(p.archived ? "Bring back" : "Archive", systemImage: "archivebox") { change(p.archived ? "Brought back" : "Archived") { $0.archived.toggle() } }; Button("Delete", systemImage: "trash", role: .destructive) { asking = true } } label: { Image(systemName: "ellipsis.circle") }.accessibilityLabel("Project options").accessibilityIdentifier("project-options") } }
            .sheet(isPresented: $adding) { AddTaskSheet(project: id) }
            .sheet(isPresented: $editing) { ProjectEditor(base: p) }
            .confirmationDialog("Delete “\(p.name)”?", isPresented: $asking, titleVisibility: .visible) { Button("Delete project", role: .destructive, action: delete) } message: { Text("Its tasks and notes stay, without a project.") }
            .navigationDestination(item: $goes) { PlanDestination(place: $0) }
        } else { EmptyNote(symbol: "folder", title: "This is no longer here", text: "It was deleted on another screen or device.").screen(look) }
    }
    private func change(_ name: String? = nil, _ body: @escaping (inout Project) -> Void) { withAnimation(.snappy(duration: 0.24)) { _ = model.change(name) { d in if let i = d.projects.firstIndex(where: { $0.id == id }) { body(&d.projects[i]) } } } }
    private func addStep() {
        let r = QuickCaptureParser.parse(step, now: model.now, calendar: model.calendar); step = ""; guard !r.title.isEmpty else { return }
        change { $0.milestones.append(Milestone(title: r.title, dueDate: r.due.map { DueDate.dateOnly(DueDate.day($0, hasTime: r.hasTime, calendar: model.calendar)) })) }
    }
    private func delete() {
        dismiss(); model.change("Deleted") { d in
            d.projects.removeAll { $0.id == id }
            for i in d.tasks.indices where d.tasks[i].projectID == id { d.tasks[i].projectID = nil }
            for i in d.notes.indices where d.notes[i].projectID == id { d.notes[i].projectID = nil }
        }
    }
}

private struct ProjectEditor: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    @State private var base: Project      // as it was when this opened, whatever arrives meanwhile
    @State private var p: Project
    init(base: Project) { _base = State(initialValue: base); _p = State(initialValue: base) }
    var body: some View {
        NavigationStack {
            Form {
                Section { TextField("Name", text: $p.name).accessibilityIdentifier("project-name"); TextField("What it is about", text: $p.details, axis: .vertical).lineLimit(1...4); ColorPicker("Color", selection: Binding { Color(hex: p.colorHex) } set: { p.colorHex = UIColor($0).hex }, supportsOpacity: false) }
                Section { DuePicker(due: p.deadline, hasTime: false, mayHaveTime: false) { d, _ in p.deadline = d } }
                Section("Notes") { TextField("Notes", text: $p.notes, axis: .vertical).lineLimit(3...12) }
            }
            .formScreen(look).navigationTitle("Edit project").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                // Only what was changed here is written: something that arrived from the Mac meanwhile stays.
                ToolbarItem(placement: .confirmationAction) { Button("Save") { model.change("Saved") { Project.saveEdit(p, base: base, in: &$0) }; dismiss() }.disabled(p == base || p.name.trimmingCharacters(in: .whitespaces).isEmpty).accessibilityIdentifier("save") }
            }
        }
    }
}

/// Written straight into the note, saved when one stops for a moment and on leaving. An empty note is not kept.
struct NoteScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.scenePhase) private var phase
    @State private var title = ""
    @State private var words = ""
    @State private var started = false
    @FocusState private var typing: Bool
    var id: UUID
    var body: some View {
        if let n = model.data.notes.first(where: { $0.id == id }) {
            VStack(alignment: .leading, spacing: 6) {
                TextField("Title", text: $title).font(.title2.weight(look.heading)).padding(.horizontal, 5).focused($typing).accessibilityIdentifier("note-title")
                TextEditor(text: $words).scrollContentBackground(.hidden).accessibilityLabel("Note").accessibilityIdentifier("note-body")
            }
            .padding(.horizontal, 14).padding(.top, 8).screen(look).navigationTitle("").navigationBarTitleDisplayMode(.inline)
            .onAppear { guard !started else { return }; started = true; title = n.title; words = n.body; typing = n.title.isEmpty && n.body.isEmpty }
            // Changed on another device while it was open and untouched here.
            .onChange(of: n) { old, new in if title == old.title { title = new.title }; if words == old.body { words = new.body } }
            .task(id: title + "\u{0}" + words) { try? await Task.sleep(for: .milliseconds(900)); if !Task.isCancelled { save() } }
            .onChange(of: phase) { if phase != .active { save() } }
            .onDisappear { save(); if title.isEmpty, words.isEmpty { model.change { $0.notes.removeAll { $0.id == id && $0.title.isEmpty && $0.body.isEmpty } } } }
        } else { EmptyNote(symbol: "note.text", title: "This is no longer here", text: "It was deleted on another screen or device.").screen(look) }
    }
    private func save() {
        guard started, let n = model.data.notes.first(where: { $0.id == id }), n.title != title || n.body != words else { return }
        model.change { d in if let i = d.notes.firstIndex(where: { $0.id == id }) { d.notes[i].title = title; d.notes[i].body = words; d.notes[i].modifiedAt = model.now } }
    }
}

/// Files, links, pages and folders of the courses, from the pages read here.
struct MaterialsFound: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var all = false
    @State private var finding: String?
    var query: String, open: (URL, String) -> Void
    var body: some View {
        let found = model.pages.find(query)
        if !found.isEmpty {
            Section {
                ForEach(all ? found : Array(found.prefix(6))) { f in
                    let folder = FolderPlace(course: f.place.course, school: f.place.school, folder: f.item.folder, path: f.place.path + [f.item.title], color: f.item.color)
                    Group {
                        if f.item.kind == "folder" { NavigationLink(value: folder) { line(f) } }
                        else if f.item.kind == "discussion" { NavigationLink(value: DiscussionPlace(url: f.item.url, title: f.item.title)) { line(f) } }
                        else { Button { guard finding == nil else { return }; finding = f.id; Task { let u = await model.pages.address(of: f.item); finding = nil; if let u { open(u, f.item.title) } } } label: { line(f) }.buttonStyle(.plain) }
                    }
                    .accessibilityIdentifier("found-material-\(f.item.title)")
                    .swipeActions(edge: .trailing) { if f.place.folder != nil { NavigationLink(value: f.place) { Label("Folder", systemImage: "folder") }.tint(look.accent) } }
                }
                if found.count > 6, !all { Button("Show all \(found.count)") { withAnimation { all = true } }.foregroundStyle(look.accent) }
            } header: { SectionTitle(text: "Materials", count: found.count) }.textCase(nil).listRowBackground(look.panel).listRowSeparatorTint(look.line)
        }
    }
    private func line(_ f: MaterialFound) -> some View {
        HStack(spacing: 10) {
            Image(systemName: CourseMaterials.symbol(f.item)).foregroundStyle(f.item.kind == "folder" ? look.course(CourseMaterials.colors[f.item.color ?? ""] ?? "#8a8f98") : look.quiet).frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(f.item.title).foregroundStyle(look.ink).lineLimit(2)
                HStack(spacing: 6) { Circle().fill(look.course(f.course.colorHex)).frame(width: 8, height: 8); Text(([f.course.nickname ?? f.course.name] + f.place.path).joined(separator: " › ")).lineLimit(1).truncationMode(.middle) }.font(.footnote).foregroundStyle(look.quiet)
            }
            Spacer(minLength: 0); if finding == f.id { ProgressView() }
        }
        .contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
}

/// What else a search finds: events, projects, notes, courses, and work whose description says it.
struct AlsoFound: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var query: String, shown: Set<WorkEntry.Ref>
    var body: some View {
        let found = Self.results(query, model, shown)
        if !found.isEmpty {
            Section {
                ForEach(found) { r in
                    switch r.kind {
                    case .assignment: if let e = r.recordID.flatMap({ model.entry(.assignment($0)) }) { WorkRow(entry: e).listRowInsets(EdgeInsets()) }
                    case .task: if let e = r.recordID.flatMap({ model.entry(.task($0)) }) { WorkRow(entry: e).listRowInsets(EdgeInsets()) }
                    case .project: if let id = r.recordID { NavigationLink(value: PlanPlace.project(id)) { line("folder", r.title, nil) }.accessibilityIdentifier("found-\(r.title)") }
                    case .note: if let id = r.recordID { NavigationLink(value: PlanPlace.note(id)) { line("note.text", r.title.isEmpty ? "Untitled" : r.title, nil) }.accessibilityIdentifier("found-\(r.title)") }
                    case .event: Button { if let d = r.date { model.showDay = LocalDate(d, zone: model.schoolZone); model.tab = .calendar } } label: { line("calendar", r.title, r.date) }.buttonStyle(.plain).accessibilityIdentifier("found-\(r.title)")
                    }
                }
            } header: { SectionTitle(text: "Also found") }.textCase(nil).listRowBackground(look.panel).listRowSeparatorTint(look.line)
        }
    }
    static func results(_ query: String, _ model: MobileModel, _ shown: Set<WorkEntry.Ref>) -> [SearchResult] {
        guard query.trimmingCharacters(in: .whitespaces).count > 1 else { return [] }
        return Search.run(query, in: model.data, limit: 40, calendar: model.calendar).filter { r in
            switch r.kind {
            case .assignment: r.recordID.map { !shown.contains(.assignment($0)) && model.entry(.assignment($0)) != nil } ?? false
            case .task: r.recordID.map { !shown.contains(.task($0)) && model.entry(.task($0)) != nil } ?? false
            default: true
            }
        }
    }
    private func line(_ symbol: String, _ title: String, _ date: Date?) -> some View {
        HStack(spacing: 10) { Image(systemName: symbol).foregroundStyle(look.quiet).frame(width: 24); Text(title).foregroundStyle(look.ink).lineLimit(2); Spacer(); if let date { Text(model.clock.text(LocalDate(date, zone: model.schoolZone), .dateTime.month().day())).font(.footnote).monospacedDigit().foregroundStyle(look.quiet) } }.frame(minHeight: 40).contentShape(Rectangle())
    }
}
