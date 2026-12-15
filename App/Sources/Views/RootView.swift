import SwiftUI
import NexusCore

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            List(selection: Binding(get: { model.section }, set: { if let s = $0 { model.section = s } })) {
                ForEach(Section.allCases) { section in
                    Label(section.rawValue, systemImage: section.icon)
                        .badge(badge(section))
                        .tag(section)
                }
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 200)
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 8) {
                    if model.isTestData { Chip("Test data", color: Theme.warm, icon: "flask") }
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
                        Button("Dismiss") { model.statusMessage = nil }.buttonStyle(.borderless)
                    }
                    .padding(10)
                    .background(.bar)
                    .transition(.move(edge: .bottom))
                }
            }
            .animation(.easeInOut(duration: 0.2), value: model.statusMessage)
        }
        .sheet(item: $model.editor) { editor in
            EditorSheet(editor: editor).environment(model)
        }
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
