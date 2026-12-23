import SwiftUI
import BackgroundTasks
import NexusCore

@main struct NexusMobileApp: App {
    @State private var model = MobileModel()
    var body: some Scene {
        WindowGroup { RootView().environment(model) }
            .backgroundTask(.appRefresh(Self.refresh)) { await model.refreshInBackground() }
    }
    static let refresh = "com.nexusdesk.mobile.refresh"
    /// iOS decides if and when; an hour is the soonest, never a promise.
    static func askForRefresh() { let r = BGAppRefreshTaskRequest(identifier: refresh); r.earliestBeginDate = Date().addingTimeInterval(3600); try? BGTaskScheduler.shared.submit(r) }
}

extension MobileModel {
    /// The other devices first, which is quick; then Schoology, if it has been a while. iOS ends this after about half a minute and may cancel it.
    func refreshInBackground() async {
        NexusMobileApp.askForRefresh(); tick()
        await syncDevices()
        if !Task.isCancelled, isConnected, school.lastRead.map({ Date().timeIntervalSince($0) > 1800 }) ?? true { await readSchoology() }
        reminders.plan(self); try? await Task.sleep(for: .seconds(1))
    }
}

struct RootView: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @State private var systemIsDark = UITraitCollection.current.userInterfaceStyle == .dark

    var body: some View {
        let look = Look.make(model.data, systemIsDark: systemIsDark), follows = (model.data.preferences.look?.theme ?? "system") == "system"
        Group {
            if let p = model.problem { ProblemScreen(text: p) }
            else if model.book.current == nil { WelcomeScreen() }
            else {
                TabView(selection: Bindable(model).tab) {
                    TodayScreen().tabItem { Label("Today", systemImage: "sun.max") }.tag(AppTab.today)
                    TasksScreen().tabItem { Label("Tasks", systemImage: "checklist") }.tag(AppTab.tasks)
                    CalendarScreen().tabItem { Label("Calendar", systemImage: "calendar") }.tag(AppTab.calendar)
                    CoursesScreen().tabItem { Label("Courses", systemImage: "books.vertical") }.tag(AppTab.courses)
                }
                .id(model.book.currentID)
                .overlay(alignment: .bottom) { if let n = model.notice { NoticeBar(notice: n).padding(.bottom, 62).transition(.move(edge: .bottom).combined(with: .opacity)) } }
                .animation(.snappy(duration: 0.22), value: model.notice?.id)
            }
        }
        .environment(\.look, look).fontDesign(look.design).tint(look.accent)
        .background(SystemStyle(isDark: $systemIsDark))
        .preferredColorScheme(follows ? nil : look.dark ? .dark : .light)
        .task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(5)); model.tick() } }
        .onChange(of: phase, initial: true) { _, p in
            if p == .background { NexusMobileApp.askForRefresh() }
            guard p == .active else { return }
            model.tick()
            Task {
                if Launch.now == nil || Launch.value("school") != nil, model.isConnected, model.school.lastRead.map({ model.now.timeIntervalSince($0) > 1800 }) ?? true || Launch.value("school") != nil { await model.readSchoology() }
                await model.syncDevices()
            }
        }
    }
}

/// The phone's own light or dark setting, even while a theme sets another for the app.
private struct SystemStyle: UIViewRepresentable {
    @Binding var isDark: Bool
    func makeUIView(context: Context) -> UIView { UIView() }
    func updateUIView(_ v: UIView, context: Context) {
        DispatchQueue.main.async { guard let s = v.window?.windowScene else { return }; let d = s.traitCollection.userInterfaceStyle == .dark; if d != isDark { isDark = d } }
    }
}

struct WelcomeScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var signingIn = false
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) { ForEach(["aurora", "koi-pond", "snow-fox"], id: \.self) { n in CourseArt(course: { var c = Course(name: n, colorHex: "#5550d6"); c.cover = "lib:px-\(n)"; return c }(), mayMove: true).frame(height: 250).clipped() } }.accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 10) {
                Text("Nexus").font(.largeTitle.weight(.bold)).accessibilityAddTraits(.isHeader)
                Text("Your classes, your work and your own plans, in one place. Everything stays on this phone.").foregroundStyle(look.quiet)
            }
            .padding(24)
            Spacer()
            VStack(spacing: 10) {
                Button { signingIn = true } label: { Text("Connect Schoology").frame(maxWidth: .infinity, minHeight: 38).foregroundStyle(look.onAccent) }.buttonStyle(.borderedProminent)
                Button { model.startLocal() } label: { Text("Start without it").frame(maxWidth: .infinity, minHeight: 38) }.buttonStyle(.bordered).accessibilityIdentifier("start-local")
                Button("Look around with a sample student") { model.startSample() }.font(.subheadline).frame(minHeight: 44).accessibilityIdentifier("start-sample")
            }
            .padding(24)
        }
        .foregroundStyle(look.ink).background(look.ground.ignoresSafeArea()).sheet(isPresented: $signingIn) { SignInScreen() }
    }
}
/// Data is there and cannot be opened. Say so, and touch nothing.
struct ProblemScreen: View {
    @Environment(\.look) private var look
    var text: String
    var body: some View { VStack { EmptyNote(symbol: "externaldrive.badge.exclamationmark", title: "Your data could not be opened", text: "Nothing has been changed or deleted. Close Nexus and open it again. If this stays, update Nexus before anything else.\n\n\(text)") }.frame(maxWidth: .infinity, maxHeight: .infinity).background(look.ground.ignoresSafeArea()) }
}
