import SwiftUI
import NexusCore

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @Environment(\.undoManager) private var undoManager
    @Environment(\.openSettings) private var openSettings
    @State private var courseName = ""

    private static let groups: [[Section]] = [[.dashboard, .schedule, .calendar], [.tasks, .school, .projects], [.inbox]]

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 180, ideal: 208, max: 260)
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
                case .settings: EmptyView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(desk.bg)
            .navigationTitle(model.section.rawValue)
            .toolbar { toolbarContent }
            .modifier(HideTitle())
            .safeAreaInset(edge: .bottom) {
                if let status = model.statusMessage {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(desk.accent)
                        Text(status).font(desk.font(13)).lineLimit(2)
                        Spacer()
                        if model.statusOffersUndo { Button("Undo") { undoManager?.undo() } }
                        Button { model.statusMessage = nil } label: { Image(systemName: "xmark") }
                            .buttonStyle(.borderless).accessibilityLabel("Dismiss")
                    }
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(desk.border.opacity(0.6)))
                    .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
                    .padding(.horizontal, 24).padding(.bottom, 14)
                    .frame(maxWidth: 640)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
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
        .onChange(of: model.settingsRequests) { openSettings() }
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

    private var sidebar: some View {
        List(selection: Binding(get: { model.section }, set: { if let s = $0 { model.section = s } })) {
            ForEach(Array(Self.groups.enumerated()), id: \.offset) { _, group in
                SwiftUI.Section {
                    ForEach(group) { section in
                        Label(section.rawValue, systemImage: section.icon)
                            .font(desk.font(14, .medium))
                            .badge(badge(section))
                            .tag(section)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .modifier(SidebarGround())
        .safeAreaInset(edge: .bottom) { SidebarFooter() }
    }

    @ToolbarContentBuilder private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button { model.showSearch = true } label: { Label("Search", systemImage: "magnifyingglass") }
                .help("Search  ⌘K")
            Menu {
                Button("New Task") { model.newTask() }.keyboardShortcut("n")
                Button("New Event") { model.editor = .newEvent(Date()) }.keyboardShortcut("n", modifiers: [.command, .shift])
                Button("New Assignment") { model.newAssignment() }.keyboardShortcut("a", modifiers: [.command, .shift])
            } label: { Label("New", systemImage: "plus") }
            .help("New  ⌘N")
        }
    }

    private func badge(_ section: Section) -> Int {
        switch section {
        case .tasks: return model.data.tasks.filter { $0.deletedAt == nil && $0.isOverdue(now: model.now) }.count
        case .school: return model.data.assignments.filter { $0.deletedAt == nil && !$0.conflicts.isEmpty }.count
        case .inbox: return InboxView.count(model.data, now: model.now)
        default: return 0
        }
    }
}

/// On a Mac the sidebar is the system's material for Nexus Light and Dark; other themes colour it themselves.
private struct SidebarGround: ViewModifier {
    @Environment(\.desk) private var desk
    func body(content: Content) -> some View {
        if desk.native { content } else {
            content.scrollContentBackground(.hidden).background(desk.sidebar).environment(\.colorScheme, desk.isDark ? .dark : .light)
        }
    }
}

/// The window title is the sidebar's selection; the page names itself, so the toolbar doesn't say it twice.
private struct HideTitle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15, *) { content.toolbar(removing: .title) } else { content }
    }
}

/// Test-data badge and the way to Settings, kept at the foot of the sidebar where a Mac app keeps them.
private struct SidebarFooter: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @Environment(\.openSettings) private var openSettings
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.isTestData { Chip("Test data", color: Theme.warm) }
            HStack {
                Button { openSettings() } label: { Label("Settings", systemImage: "gearshape") }
                    .buttonStyle(.plain).foregroundStyle(desk.muted).font(desk.font(13))
                    .help("Settings  ⌘,")
                Spacer()
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
    }
}
