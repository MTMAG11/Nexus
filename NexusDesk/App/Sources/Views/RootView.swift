import SwiftUI
import NexusCore

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @Environment(\.undoManager) private var undoManager
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow
    @State private var courseName = ""
    @AppStorage("sidebarCompact") private var compactSidebar = false

    /// Small text straight on the page needs a quieter picture than pages whose text is on cards do.
    private var veil: Double {
        switch model.section {
        case .calendar, .schedule: 0.62
        case .dashboard: desk.style.panel == .window ? 0 : 0.5
        case .tasks, .inbox: desk.style.panel == .window || desk.style.panel == .card ? 0 : 0.5
        default: 0
        }
    }

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            SidebarView(compact: $compactSidebar)
                .navigationSplitViewColumnWidth(min: compactSidebar ? 60 : 204, ideal: compactSidebar ? 60 : CGFloat(desk.style.navWidth) + 24, max: compactSidebar ? 60 : 300)
        } detail: {
            Group {
                switch model.section {
                case .dashboard: DashboardView().frame(maxWidth: CGFloat(desk.style.contentWidth) * DeskFonts.boost)
                case .schedule: ScheduleView()
                case .calendar: CalendarView()
                case .tasks: TasksView().frame(maxWidth: CGFloat(desk.style.contentWidth) * DeskFonts.boost)
                case .school: SchoolView().frame(maxWidth: CGFloat(desk.style.contentWidth) * DeskFonts.boost)
                case .grades: GradesView().frame(maxWidth: CGFloat(desk.style.contentWidth) * DeskFonts.boost)
                case .projects: ProjectsView().frame(maxWidth: CGFloat(desk.style.contentWidth) * DeskFonts.boost)
                case .inbox: InboxView().frame(maxWidth: CGFloat(desk.style.contentWidth) * DeskFonts.boost)
                case .letters: SchoolInboxView().frame(maxWidth: CGFloat(desk.style.contentWidth) * DeskFonts.boost)
                case .settings: EmptyView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(DeskBackdrop(veil: veil))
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
                    .deskGlass(Capsule(), interactive: false)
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
        .asksAboutDevices(model)
        .onChange(of: model.settingsRequests) { openSettings() }
        .onChange(of: model.focusRequests) { openWindow(id: "focus") }
        .onChange(of: model.school.visits) { if let v = model.school.visit { openWindow(id: "schoology", value: v) } }
        .sheet(isPresented: Binding(get: { model.school.isSigningIn }, set: { model.school.isSigningIn = $0 })) { SchoolSignIn().environment(model) }
        .onOpenURL { u in if let l = DeepLink(u) { model.open(l) } }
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
                case .days(let d): SchoolDaysSheet(draft: d ?? SchoolDayDraft(on: model.schoolToday))
                case .editDay(let t, let s, let d): DayEditorSheet(timetableID: t, templateID: s, date: d)
                }
            }.environment(model)
        }
        .sheet(isPresented: $model.showPlanning) { PlanningSheet().environment(model) }
        .sheet(isPresented: $model.showReport) { ReportView().environment(model) }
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

    @ToolbarContentBuilder private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button { model.showSearch = true } label: { Label("Search", systemImage: "magnifyingglass") }
                .help("Search  ⌘K")
            Menu {
                Button("New Task") { model.newTask() }.keyboardShortcut("n")
                Button("New Event") { model.newEvent(on: model.calendarToday) }.keyboardShortcut("n", modifiers: [.command, .shift])
                Button("New Assignment") { model.newAssignment() }.keyboardShortcut("a", modifiers: [.command, .shift])
            } label: { Label("New", systemImage: "plus") }
            .help("New  ⌘N")
        }
    }
}

/// The window title is the sidebar's selection; the page names itself, so the toolbar doesn't say it twice.
private struct HideTitle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15, *) { content.toolbar(removing: .title) } else { content }
    }
}
