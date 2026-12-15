import SwiftUI
import NexusCore

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undoManager
    @State private var courseName = ""

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            List(selection: Binding(get: { model.section }, set: { if let s = $0 { model.section = s } })) {
                ForEach(Section.allCases) { section in
                    Label { Text(section.rawValue) } icon: { Image(systemName: section.icon).foregroundStyle(section.color) }
                        .badge(badge(section))
                        .tag(section)
                }
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 200)
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 8) {
                    if model.isTestData { Chip("Test data", color: Theme.warm) }
                    Button { model.showSearch = true } label: {
                        HStack { Image(systemName: "magnifyingglass"); Text("Search"); Spacer(); Text("⌘K").foregroundStyle(.tertiary) }
                    }
                    Button { model.newTask() } label: {
                        HStack { Image(systemName: "plus"); Text("New Task"); Spacer(); Text("⌘N").foregroundStyle(.tertiary) }
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .padding(14)
            }
        } detail: {
            Group {
                switch model.section {
                case .dashboard: DashboardView()
                case .schedule: ScheduleView()
                case .calendar: CalendarView()
                case .tasks: TasksView()
                case .school: SchoolView()
                case .projects: ProjectsView()
                case .inbox: InboxView()
                case .settings: SettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .safeAreaInset(edge: .bottom) {
                if let status = model.statusMessage {
                    HStack {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent)
                        Text(status).lineLimit(2)
                        Spacer()
                        if model.statusOffersUndo {
                            Button("Undo") { undoManager?.undo() }
                        }
                        Button { model.statusMessage = nil } label: { Image(systemName: "xmark") }
                            .buttonStyle(.borderless).accessibilityLabel("Dismiss")
                    }
                    .padding(10)
                    .background(.bar)
                    .transition(.move(edge: .bottom))
                }
            }
            .animation(.easeInOut(duration: 0.2), value: model.statusMessage)
            // Messages clear themselves so the bar doesn't linger.
            .task(id: model.statusMessage) {
                guard model.statusMessage != nil else { return }
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                if !Task.isCancelled { model.statusMessage = nil }
            }
        }
        .onAppear { model.undoManager = undoManager }
        .onChange(of: undoManager) { model.undoManager = undoManager }
        .alert("New course", isPresented: Binding(get: { model.newCourseFor != nil }, set: { if !$0 { model.newCourseFor = nil } })) {
            TextField("Course name", text: $courseName)
            Button("Add") {
                let name = courseName.trimmingCharacters(in: .whitespacesAndNewlines)
                if let ids = model.newCourseFor, !name.isEmpty { model.bulk(.course(name), ids) }
                courseName = ""
            }
            Button("Cancel", role: .cancel) { courseName = "" }
        }
        .sheet(item: $model.editor) { editor in
            EditorSheet(editor: editor).environment(model)
        }
        .sheet(item: $model.timetableSheet) { sheet in
            Group {
                switch sheet {
                case .setup: TimetableSetupSheet()
                case .edit(let id): TimetableEditSheet(id: id)
                case .removeDay(let d): RemoveDaySheet(day: d)
                case .special(let d): SpecialScheduleSheet(day: d)
                case .correct(let d): CorrectRotationSheet(day: d)
                case .newTerm(let id): NewTermSheet(from: id)
                case .academic: AcademicPeriodsSheet()
                case .editDay(let t, let s, let d): DayEditorSheet(timetableID: t, templateID: s, date: d)
                }
            }.environment(model)
        }
        .sheet(isPresented: $model.showPlanning) { PlanningSheet().environment(model) }
        .sheet(isPresented: $model.showSearch) { SearchView().environment(model) }
        .sheet(isPresented: Binding(get: { !model.data.preferences.onboardingDone }, set: { _ in })) {
            OnboardingView().environment(model)
        }
        .alert("Something went wrong", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    private func badge(_ section: Section) -> Int {
        switch section {
        case .tasks: return model.data.tasks.filter { $0.deletedAt == nil && $0.isOverdue(now: model.now) }.count
        case .school: return model.data.assignments.filter { $0.deletedAt == nil && !$0.conflicts.isEmpty }.count
        case .inbox: return InboxView.inbox(model.data).count
        default: return 0
        }
    }
}
