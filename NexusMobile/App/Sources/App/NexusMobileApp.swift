import SwiftUI
import BackgroundTasks
import NexusArt
import NexusCore

@main struct NexusMobileApp: App {
    @State private var model: MobileModel
    /// Before any screen: iOS also starts the app without one, for a button on the Lock Screen.
    init() { let m = MobileModel(); _model = State(initialValue: m); Commands.model = m; Commands.run = { await m.obey($0) } }
    var body: some Scene {
        WindowGroup { RootView().environment(model).task { await WebStores.finish(keeping: Set(model.book.accounts.compactMap(\.webSession))) } }
            .commands {
                CommandGroup(replacing: .newItem) { Button("New Task") { model.open(.add(nil)) }.keyboardShortcut("n") }
                CommandMenu("Go") {
                    Button("Today") { model.open(.today) }.keyboardShortcut("1"); Button("Tasks") { model.open(.tasks) }.keyboardShortcut("2"); Button("Calendar") { model.open(.calendar(nil)) }.keyboardShortcut("3"); Button("Courses") { model.open(.courses) }.keyboardShortcut("4")
                    Divider(); Button("Focus Timer") { model.focusOn(nil) }.keyboardShortcut("f", modifiers: [.command, .shift]); Button("Appearance") { model.open(.appearance) }.keyboardShortcut("t", modifiers: [.command, .shift])
                }
            }
            .backgroundTask(.appRefresh(Self.refresh)) { await model.refreshInBackground() }
    }
    static let refresh = "com.nexusdesk.mobile.refresh"
    /// iOS decides if and when; an hour is the soonest, never a promise.
    static func askForRefresh() { let r = BGAppRefreshTaskRequest(identifier: refresh); r.earliestBeginDate = Date().addingTimeInterval(3600); try? BGTaskScheduler.shared.submit(r) }
}

extension MobileModel {
    /// The other devices first, which is quick; then what is coming up in Schoology, if it has been a while. iOS allows about half a minute for all
    /// of it and ends an app that takes longer, so this stops itself before, and at once when iOS says so.
    func refreshInBackground(within limit: Duration = .seconds(24)) async {
        NexusMobileApp.askForRefresh(); tick()
        let work = Task { await syncDevices(); meetSafari(); if !Task.isCancelled, wantsReading { await readSchoology(inBackground: true) }; if !Task.isCancelled { await exports.run() } }
        let clock = Task { try await Task.sleep(for: limit); work.cancel(); await exchange.stop() }
        await withTaskCancellationHandler { await work.value } onCancel: { work.cancel(); Task { @MainActor in await self.exchange.stop() } }
        clock.cancel()
        guard !Task.isCancelled else { return }
        await reminders.planNow(self)
    }
}

struct RootView: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @State private var showsSetup = false
    #if NEXUS_ONE
    @State private var room = SchoolRoom()
    #endif
    /// Of the whole window; an iPad sharing its screen with another app may have a phone's.
    @State private var width: CGFloat = 0
    /// The side bar as the student left it: 0 goes by the width, 1 whole, 2 only its symbols.
    @AppStorage("sideBar") private var folded = 0
    @State private var systemIsDark = UITraitCollection.current.userInterfaceStyle == .dark

    var body: some View {
        let look = Look.make(model.data, look: model.wornLook, systemIsDark: systemIsDark), follows = (model.wornLook?.theme ?? "system") == "system"
        Group {
            if let p = model.problem { ProblemScreen(text: p) }
            else if model.book.current == nil { WelcomeScreen() }
            else if let s = Launch.value("show") { NavigationStack { if s == "appearance" { AppearanceScreen() } else if s == "backups" { BackupScreen() } } }
            else {
                let side = width >= 720, whole = (folded == 0 ? width >= 1000 : folded == 1) && model.studio == nil
                HStack(spacing: 0) {
                    if side { SideBar(whole: whole) { withAnimation(.snappy(duration: 0.22)) { folded = whole ? 2 : 1 } }.transition(.move(edge: .leading)) }
                    TabView(selection: Bindable(model).tab) {
                        page(side) { TodayScreen() }.tabItem { Label("Today", systemImage: "sun.max") }.tag(AppTab.today)
                        page(side) { TasksScreen() }.tabItem { Label("Tasks", systemImage: "checklist") }.tag(AppTab.tasks)
                        page(side) { CalendarScreen() }.tabItem { Label("Calendar", systemImage: "calendar") }.tag(AppTab.calendar)
                        page(side) { CoursesScreen() }.tabItem { Label("Courses", systemImage: "books.vertical") }.tag(AppTab.courses)
                        #if NEXUS_ONE
                        SchoolTab(room: room).toolbarVisibility(side ? .hidden : .automatic, for: .tabBar).tabItem { Label("Schoology", systemImage: "graduationcap") }.tag(AppTab.school)
                        #endif
                        if side {
                            page(true) { NavigationStack { InboxScreen().workDestinations() } }.tag(AppTab.inbox)
                            page(true) { NavigationStack { GPAScreen().workDestinations() } }.tag(AppTab.grades)
                            page(true) { NavigationStack { ProjectsScreen().workDestinations() } }.tag(AppTab.projects)
                        }
                    }
                    .tabViewStyle(.tabBarOnly)
                }
                .onChange(of: side, initial: true) { model.hasSide = side; if !side { model.tab = model.tab.onPhone } }
                .id(model.book.currentID)
                .celebrates()
                // Beside the page on an iPad; on an iPhone under it, with the page still live above.
                .inspector(isPresented: Binding { model.studio != nil } set: { if !$0, model.studio != nil { model.closeStudio(keep: false) } }) { StudioPanel().environment(\.look, look).environment(\.systemIsDark, systemIsDark).fontDesign(look.design).tint(look.accent) }
                .overlay(alignment: .bottom) { if let n = model.notice { NoticeBar(notice: n).padding(.leading, side ? whole ? 244 : 68 : 0).padding(.bottom, model.hasSide ? model.focus == nil ? 16 : 72 : model.focus == nil ? 62 : 118).transition(.move(edge: .bottom).combined(with: .opacity)) } }
                .animation(.snappy(duration: 0.22), value: model.notice?.id)
                .asksAboutDevices(model, isActive: phase == .active)
            }
        }
        .environment(\.look, look).fontDesign(look.design).tint(look.accent)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .background(look.side.ignoresSafeArea()).modifier(TextSize(scale: look.scale))
        .background(SystemStyle(isDark: $systemIsDark))
        .onChange(of: look.id + look.face, initial: true) { look.dressBars() }
        .sheet(isPresented: Bindable(model).wantsDrive) { NavigationStack { SyncScreen(way: .drive).toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { model.wantsDrive = false }.accessibilityIdentifier("drive-done") } } }.environment(\.look, look).tint(look.accent) }
        .sheet(isPresented: $showsSetup) { SetupScreen().environment(\.look, look).tint(look.accent) }
        .sheet(item: Binding { model.visit == .focus ? nil : model.visit } set: { if $0 == nil, model.visit != .focus { model.visit = nil } }) { VisitSheet(visit: $0).environment(\.look, look).fontDesign(look.design).tint(look.accent) }
        .sheet(isPresented: Binding { model.visit == .focus } set: { if !$0, model.visit == .focus { model.visit = nil } }) { FocusScreen().environment(\.look, look) }
        .onOpenURL { u in
            #if DEBUG
            // A reminder a developer can wait for: an invented task that is due in a minute.
            if u.host() == "shapes", u.path() == "/remind" { model.change("Test reminder") { var t = TaskItem(title: "Nexus test"); t.dueDate = Date().addingTimeInterval(70); t.hasTime = true; $0.tasks.append(t) }; return }
            if u.host() == "shapes", u.path() == "/remind-over" { model.change { for i in $0.tasks.indices where $0.tasks[i].title.hasPrefix("Nexus test") || $0.tasks[i].title == String(repeating: "a", count: 23) { $0.tasks[i].deletedAt = Date() } }; return }
            if u.host() == "shapes", u.path() == "/later" { model.change("Moved") { for i in $0.tasks.indices where $0.tasks[i].title.hasPrefix("Nexus test") && $0.tasks[i].deletedAt == nil { $0.tasks[i].dueDate = $0.tasks[i].dueDate?.addingTimeInterval(86_400) } }; return }
            if u.host() == "shapes", u.path().hasPrefix("/see-") { PageShapes.see(u.path(), model); return }
            if u.host() == "shapes" { Task { await PageShapes.survey(model, onlyTab: u.path() == "/tab", talk: ["/talk": "talk", "/more": "more"][u.path()]) }; return }
            #endif
            if let l = DeepLink(u) { model.open(l) }
        }
        .onChange(of: model.wantsSetup) { _, w in guard w else { return }; model.wantsSetup = false; Task { try? await Task.sleep(for: .milliseconds(model.book.current == nil ? 0 : 700)); showsSetup = true } }      // once the settings are out of the way
        .preferredColorScheme(follows ? nil : look.dark ? .dark : .light)
        .environment(\.systemIsDark, systemIsDark)
        .task {
            #if DEBUG
            if Launch.has("signin-report") { await SignInReport.run(model) }
            // A task is moved by an hour on another device while it is open here.
            if let title = Launch.value("arrives") { try? await Task.sleep(for: .seconds(30)); model.change { d in for i in d.tasks.indices where d.tasks[i].title == title { d.tasks[i].dueDate = d.tasks[i].dueDate?.addingTimeInterval(3600) } } }
            #endif
        }
        #if NEXUS_ONE
        .modifier(SchoolWatch(room: room))
        #endif
        .task(id: phase == .background) { while phase != .background, !Task.isCancelled { try? await Task.sleep(for: .seconds(5), tolerance: .seconds(1)); if !Task.isCancelled { model.tick() } } }      // the refresh in the background has its own look
        .onChange(of: phase, initial: true) { _, p in
            if p == .background { model.google.watch(false); model.exports.watch(false); model.watchFolder(nil); model.finishSharing(); model.meetSafari(); model.leaveGlance(); NexusMobileApp.askForRefresh() }
            guard p == .active else { return }
            model.tick(); model.settleFocus(); model.google.watch(true); model.exports.watch(true)
            Task { await Live.show(model.focus); await model.showClasses() }
            Task {
                if Launch.now == nil || Launch.value("school") != nil, model.isConnected, model.wantsReading || Launch.value("school") != nil { await model.readSchoology() }
                await model.syncDevices()
            }
        }
    }
}

extension RootView {
    private func page<S: View>(_ side: Bool, @ViewBuilder _ s: @escaping () -> S) -> some View { WithFocus(screen: s).toolbarVisibility(side ? .hidden : .automatic, for: .tabBar) }
}

/// The timer that runs, under a screen and in nobody's way: laid over it, it hid the screen's own buttons (seen on a real phone, 2026-12-26).
private struct WithFocus<S: View>: View {
    @ViewBuilder var screen: () -> S
    var body: some View { VStack(spacing: 0) { screen(); FocusBar() } }
}

/// A place opened from outside, with a way back to where the student was.
private struct VisitSheet: View {
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    var visit: Visit
    var body: some View {
        if case .add(let t) = visit { AddTaskSheet(text: t) }
        else {
            NavigationStack {
                Group { switch visit { case .work(.assignment(let id)): AssignmentScreen(id: id); case .work(.task(let id)): TaskScreen(id: id); case .appearance: AppearanceScreen(); case .talk(let d): DiscussionScreen(place: d); default: RemindersScreen() } }
                    .workDestinations().toolbar { ToolbarItem(placement: .topBarLeading) { Button("Close") { dismiss() } } }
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

/// The first thing a student sees, in the words and over the pictures it has on every device.
struct WelcomeScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dynamicTypeSize) private var type
    @State private var signingIn = false
    private static let art = ["hanami", "lily-pond", "meadow", "cloud-sea", "ringed-giant", "cathedral-wood"]
    var body: some View {
        GeometryReader { g in
            let wide = g.size.width >= 720
            Group {
                if wide {
                    HStack(spacing: 0) { ScrollView { words.padding(44).frame(maxWidth: 520, minHeight: g.size.height) }.scrollBounceBehavior(.basedOnSize).frame(maxWidth: .infinity); mosaic(rows: 3, columns: 2, gap: 14).padding(14).frame(width: g.size.width * 0.46) }
                } else if type.isAccessibilitySize { ScrollView { words.padding(24) } }
                else { VStack(spacing: 0) { mosaic(rows: 2, columns: 3, gap: 8).padding(.horizontal, 8).frame(minHeight: 150, maxHeight: 330); words.padding(24).layoutPriority(1) } }
            }.frame(width: g.size.width, height: g.size.height)
        }
        .foregroundStyle(look.ink).background(Ground(look: look)).sheet(isPresented: $signingIn) { SignInScreen() }
    }
    private func mosaic(rows: Int, columns: Int, gap: CGFloat) -> some View {
        VStack(spacing: gap) { ForEach(0..<rows, id: \.self) { r in HStack(spacing: gap) { ForEach(0..<columns, id: \.self) { c in
            if let a = ArtLibrary.find(ArtItem.id(Self.art[r * columns + c])) { Color.clear.overlay { ArtPicture(a, plays: !signingIn && !model.wantsSetup) }.clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous)) }
        } } } }.accessibilityHidden(true)
    }
    @State private var asksWhere = false
    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            NexusMark(size: 46).padding(.bottom, 14)
            Text("Welcome to Nexus").font(look.title(.largeTitle)).fontDesign(nil).accessibilityAddTraits(.isHeader)
            Text("All your school stuff in one place, and it looks the way you want.").foregroundStyle(look.quiet).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            VStack(spacing: 10) {
                way("Sign in to Schoology", "graduationcap", main: true) { signingIn = true }
                way("I have Nexus on another device", "laptopcomputer.and.iphone") { if SyncWay.offered.contains(.drive) { asksWhere = true } else { model.wantsSetup = true } }.accessibilityIdentifier(SyncWay.offered.contains(.drive) ? "from-another" : "from-mac")
                    .confirmationDialog("How does it sync there?", isPresented: $asksWhere, titleVisibility: .visible) {
                        Button("Through Google Drive") { model.startLocal(); model.wantsDrive = true }.accessibilityIdentifier("from-drive")
                        Button("With a code from my Mac") { model.wantsSetup = true }.accessibilityIdentifier("from-mac")
                    }
            }.padding(.top, 22)
            HStack { Button("Start without Schoology") { model.startLocal() }.accessibilityIdentifier("start-local"); Spacer(); Button("See a sample") { model.startSample() }.accessibilityIdentifier("start-sample") }.font(.subheadline).foregroundStyle(look.accent).frame(minHeight: 44).padding(.top, 8)
            Text("Your Schoology password only ever goes to your school’s own page.").font(.footnote).foregroundStyle(look.quiet).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func way(_ title: String, _ icon: String, main: Bool = false, _ go: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        return Button(action: go) { HStack(spacing: 13) { Image(systemName: icon).font(.body.weight(.medium)).frame(width: 28); Text(title).font(.body.weight(.semibold)); Spacer(minLength: 0) }.padding(.horizontal, 16).frame(minHeight: 54).foregroundStyle(main ? look.onAccent : look.ink).background(main ? look.accent : look.panel, in: shape).overlay { if !main { shape.strokeBorder(look.line) } }.contentShape(shape) }.buttonStyle(Press())
    }
}
/// Data is there and cannot be opened. Say so, and touch nothing.
struct ProblemScreen: View {
    @Environment(\.look) private var look
    var text: String
    var body: some View { VStack { EmptyNote(symbol: "externaldrive.badge.exclamationmark", title: "Your data could not be opened", text: "Nothing has been changed or deleted. Close Nexus and open it again. If this stays, update Nexus before anything else.\n\n\(text)") }.frame(maxWidth: .infinity, maxHeight: .infinity).background(look.ground.ignoresSafeArea()) }
}
