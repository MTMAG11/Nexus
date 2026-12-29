import SwiftUI
import WebKit
import NexusCore

// Nexus and Schoology in one app: a proof of concept (docs/mobile-one-app.md). Everything of Nexus Mobile, and one more tab with Schoology in it, using
// the account's own sign-in and running the extension, which exchanges its values with this app the way it does with Nexus Desk on a Mac.

/// What the extension of the account that is open says and hears.
@MainActor @Observable final class SchoolRoom {
    private(set) var browser: SchoolBrowser?
    @ObservationIgnored private var open: (account: UUID, session: UUID)?
    @ObservationIgnored private var told = 0
    /// One page for one sign-in. Another account, another sign-in or none: the page before it is ended.
    func fit(_ m: MobileModel) {
        let a = m.book.current, now = a.flatMap { a in a.webSession.flatMap { s in a.school.map { (a.id, s, $0) } } }
        if let open, let now, open == (now.0, now.1) { return }
        browser?.end(); browser = nil; open = nil
        guard let (id, session, who) = now else { return }
        open = (id, session)
        // What the extension keeps is the account's, not the sign-in's: it is there again after signing out and in.
        browser = SchoolBrowser(inside: Place(id: id, school: School(host: who.host), user: who.userId), session: session) { [weak m] in m?.answer($0, for: id) ?? ["ok": false, "error": "Nexus is closed."] }
    }
    func close() { browser?.end(); browser = nil; open = nil }
    /// The student changed something in Nexus: the extension hears of it at once.
    /// The app has read, or its answer about grades is another one.
    func nudge() { browser?.tell() }
    func wake() { browser?.wake(); browser?.tell() }
    /// What the extension keeps, fresh, for a backup. It is woken for that; when it does not answer, what it gave last is used.
    func gather(_ m: MobileModel) async {
        guard m.book.current?.webSession != nil else { return }
        fit(m); m.wantsExtensionBackup = true; browser?.wake()
        for n in 0..<48 where m.wantsExtensionBackup { if n % 8 == 0 { wake() }; try? await Task.sleep(for: .milliseconds(250)) }
        m.wantsExtensionBackup = false
    }
    func tell(_ version: Int) { guard version != told else { return }; told = version; browser?.tell() }
}

struct SchoolTab: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var signingIn = false
    var room: SchoolRoom
    var body: some View {
        Group {
            if let b = room.browser { InSchool().environment(b).id(ObjectIdentifier(b)) }
            else { EmptyNote(symbol: "graduationcap", title: "Schoology", text: model.book.current?.kind == .sample ? "The sample student has no school to open." : "Sign in once, here or in Settings.", action: model.book.current?.kind == .sample ? nil : ("Sign in", { signingIn = true })).frame(maxHeight: .infinity) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(look.ground.ignoresSafeArea())
        .sheet(isPresented: $signingIn) { SignInScreen() }
    }
}

private struct InSchool: View {
    @Environment(MobileModel.self) private var model
    @Environment(SchoolBrowser.self) private var browser
    @Environment(\.look) private var look
    var body: some View {
        @Bindable var b = browser
        @Bindable var f = browser.files
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Button { browser.web?.goBack() } label: { Image(systemName: "chevron.left").font(.body.weight(.semibold)).frame(width: 44, height: 44) }.buttonStyle(SmallButton()).opacity(browser.canGoBack ? 1 : 0).disabled(!browser.canGoBack).accessibilityLabel("Back").accessibilityIdentifier("page-back")
                Text(name).font(.headline).foregroundStyle(look.ink).lineLimit(1).frame(maxWidth: .infinity).accessibilityIdentifier("school-title")
                Menu {
                    if browser.isCourse { Section { Button("Course Notifications", systemImage: "bell.badge") { browser.courseNotifications() }.accessibilityIdentifier("course-notifications") } }
                    Button("Courses", systemImage: "books.vertical") { browser.show("courses") }
                    Button("Assignments", systemImage: "checklist") { browser.show("assignments") }
                    if model.book.current?.readsGrades == true { Button("Grades", systemImage: "chart.bar") { browser.show("grades") } }
                    Button("Messages", systemImage: "envelope") { browser.original("messages") }
                    Button("Notifications", systemImage: "bell") { browser.original("home/notifications") }
                    Button("Groups", systemImage: "person.3") { browser.original("groups") }
                    Menu("More", systemImage: "square.grid.2x2") {
                        Button("Recent activity", systemImage: "clock") { browser.original("home/recent-activity") }
                        Button("Schoology calendar", systemImage: "calendar") { browser.original("calendar") }
                        Button("Resources", systemImage: "tray.full") { browser.original("resources") }
                        if let u = model.book.current?.school?.userId { Button("My profile", systemImage: "person.crop.circle") { browser.original("user/\(u)") } }
                        Button("Schoology home", systemImage: "house") { browser.original() }
                    }.accessibilityIdentifier("school-rest")
                    Section {
                        Button("Search", systemImage: "magnifyingglass") { browser.show("search") }
                        Button("Bookmarks", systemImage: "bookmark") { browser.show("library") }
                        if browser.view == nil { Toggle("Schoology’s own menu", systemImage: "menubar.rectangle", isOn: $b.showsMenu) }
                        Button("Extension settings", systemImage: "gearshape") { browser.show("settings") }
                        Button("Reload", systemImage: "arrow.clockwise") { browser.again() }
                    }
                } label: { Image(systemName: "ellipsis").font(.body.weight(.semibold)).frame(width: 44, height: 44) }.menuStyle(.button).buttonStyle(SmallButton()).menuOrder(.fixed).accessibilityLabel("More of Schoology").accessibilityIdentifier("school-more")
            }
            .padding(.horizontal, 4)
            SchoolWebPage(ground: look.ground)
        }
        .quickLookPreview($f.shown, in: browser.files.files)
        .alert("That is a different account", isPresented: $b.stranger) { Button("Sign out", role: .destructive) { Task { await browser.signOut() } } } message: { Text("Nexus holds somebody else’s work here. Sign out and in again as yourself, or add the other person under Accounts.") }
        .overlay(alignment: .top) { if let p = browser.extensionProblem { Text("Nexus: " + p).font(.footnote).padding(8).background(.thinMaterial).accessibilityIdentifier("extension-problem") } }
    }
    private var name: String {
        if browser.at == .signingIn, browser.hasPage { return "Sign in" }
        let t = browser.title.replacingOccurrences(of: #"\s*[|\-–]\s*Schoology\s*$"#, with: "", options: .regularExpression); return t.isEmpty || browser.fetching || browser.view != nil ? "Schoology" : t
    }
}

/// What the Schoology tab has to hear of from the rest of the app. Apart from the root view, whose chain is long enough for the compiler.
struct SchoolWatch: ViewModifier {
    @Environment(MobileModel.self) private var model
    var room: SchoolRoom
    private var shared: Int {
        let all = model.data.sharedValues, newest = all.map(\.at.ms).max() ?? 0
        return all.count + Int(newest % 1_000_000_007)
    }
    func body(content: Content) -> some View {
        content
            .onAppear {
                #if DEBUG
                PageShapes.tab = { room.browser?.web }
                #endif
                model.gatherExtension = { await room.gather(model) }; model.nudgeExtension = { room.fit(model); room.wake() }
                model.visitSchool = { u in room.fit(model); guard let b = room.browser else { return false }; b.visit(u); model.visit = nil; model.tab = .school; return true } }
            .onChange(of: model.school.isReading) { _, r in if !r { room.nudge() } }
            .onChange(of: model.book.current?.readsGrades) { _, _ in room.nudge() }
            .onChange(of: model.gradesHidden) { _, _ in room.nudge() }
            .onChange(of: model.tab == .school, initial: true) { _, here in if here { room.fit(model) } }
            .onChange(of: model.book.current) { _, _ in if room.browser != nil || model.tab == .school { room.fit(model) } }
            .onChange(of: shared) { _, v in room.tell(v) }
    }
}
