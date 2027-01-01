import SwiftUI
import QuickLook
import NexusCore

// Signing in to Schoology, and Schoology's own pages: for handing in, tests, posting and everything else Nexus leaves to the school.

/// The way in, where a course could show more.
struct SchoolDoor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "folder").foregroundStyle(desk.muted)
            Text("Sign in to Schoology here to see the course's files, updates, grades and people.").font(desk.font(13)).foregroundStyle(desk.muted)
            Spacer(minLength: 8)
            Button("Sign In…") { model.school.isSigningIn = true }
        }
        .deskSurface(padding: 12)
    }
}

struct SchoolAccountRows: View {
    @Environment(AppModel.self) private var model
    @State private var leaving = false
    var body: some View {
        let s = model.school
        if s.isIn {
            LabeledContent("Signed in", value: s.host)
            if s.isReading { LabeledContent("Last read") { HStack(spacing: 6) { ProgressView().controlSize(.small); Text("Reading…") } } }
            else { LabeledContent("Last read", value: Format.stamp(s.lastRead)) }
            if let p = s.problem { Text("\(p.title). \(p.text)").foregroundStyle(Theme.warm) }
            Toggle("Read my grades too", isOn: Binding { s.readsGrades } set: { s.setGrades($0) })
            HStack {
                Button("Read Now") { Task { await s.read() } }.disabled(s.isReading)
                if s.problem == .signedOut || s.problem == .otherAccount { Button("Sign In Again…") { s.isSigningIn = true } }
                Spacer()
                Button("Sign Out…") { leaving = true }
                    .confirmationDialog("Sign out of Schoology on this Mac?", isPresented: $leaving) { Button("Sign Out", role: .destructive) { Task { await s.signOut() } } } message: { Text("Everything that was read stays here. It just stops updating from this Mac.") }
            }
        } else {
            Hint("Sign in and Nexus reads your courses by itself, without Chrome. You sign in on your school's own page, so Nexus never sees your password.")
            Button("Sign In…") { s.isSigningIn = true }
        }
    }
}

/// Signing in happens on the school's own page. Nexus learns only which account it was.
struct SchoolSignIn: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @Environment(\.dismiss) private var dismiss
    @State private var going: Going?
    @State private var grades = true
    @State private var taken = false
    @State private var failure: String?
    private struct Going { var id: UUID, page: SchoolSession, school: School }
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Sign in to Schoology").font(desk.font(15, .semibold, heading: true)); Spacer()
                if going != nil, model.school.account == nil { Button("Another school") { drop() } }
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(12)
            Divider()
            if let g = going { Page(session: g.page, expected: model.school.account, grades: $grades, failure: failure, restart: { begin(g.school) }) { finish($0, g) }.id(g.id) }
            else { Form { SchoolPicker(elsewhere: "It uses an address of its own, which Nexus can't open yet. The calendar link or the Chrome extension still works.") { begin($0) } }.formStyle(.grouped) }
        }
        .frame(width: 880, height: 680)
        .onAppear { if going == nil, let a = model.school.account { begin(School(host: a.host)) } }
        .onDisappear { drop() }
    }
    /// A sign-in that was given up leaves nothing behind.
    private func drop() { guard let g = going else { return }; g.page.close(); going = nil; if !taken { Task { await SchoolSession.forget(g.id) } } }
    private func begin(_ s: School) {
        drop(); failure = nil
        let id = UUID(), page = SchoolSession(site: SchoolSite(host: s.host), session: id, hostIsOpen: s.hostIsOpen)
        page.open(URL(string: s.start)!); going = Going(id: id, page: page, school: s)
    }
    private func finish(_ who: SyncAccount, _ g: Going) {
        guard !taken else { return }; taken = true
        Task {
            do { try await model.school.connect(who, session: g.id, grades: grades); SchoolList.add(g.school.hostIsOpen && who.host != School.common ? School(host: who.host) : g.school, .standard); dismiss() }
            catch { taken = false; failure = error.localizedDescription }
        }
    }
    private struct Page: View {
        @Environment(\.desk) private var desk
        @ObservedObject var session: SchoolSession
        var expected: SyncAccount?
        @Binding var grades: Bool
        var failure: String?, restart: () -> Void, done: (SyncAccount) -> Void
        var body: some View {
            if let who = session.user {
                VStack(spacing: 14) {
                    Spacer()
                    let other = expected.map { $0 != who } ?? false
                    Image(systemName: other ? "person.crop.circle.badge.questionmark" : "checkmark.circle").font(.system(size: 40)).foregroundStyle(other ? desk.danger : desk.accent)
                    Text(other ? "That's a different account" : "You're signed in").font(desk.font(20, .semibold, heading: true))
                    if other { Text("This Mac already has another Schoology account's work in it, and it keeps one. Nothing was changed.").foregroundStyle(desk.muted); Button("Sign in as someone else", action: restart).buttonStyle(.borderedProminent) }
                    else {
                        Toggle("Read my grades too", isOn: $grades).toggleStyle(.checkbox)
                        if let failure { Text(failure).foregroundStyle(desk.danger).multilineTextAlignment(.center) }
                        Button("Continue") { done(who) }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                    }
                    Spacer()
                }
                .frame(maxWidth: 460, maxHeight: .infinity)
            } else {
                HStack(spacing: 6) { Image(systemName: "lock.fill").imageScale(.small); Text(session.web.url?.host ?? session.site.host); if session.isLoading { ProgressView().controlSize(.mini) } }.font(desk.font(12)).foregroundStyle(desk.muted).padding(.vertical, 6)
                WebBox(web: session.web).overlay {
                    if session.refusedByGoogle { cover("hand.raised", "Google doesn't allow signing in here", "For this account Google wants a real browser. Nexus Extension in Chrome, or the calendar link, still brings your work here.") }
                    else if let p = session.problem { cover("wifi.exclamationmark", p == .offline ? p.title : "The school's page didn't open", p == .offline ? "Signing in needs a connection." : "Try again, or check the school.") }
                }
            }
        }
        private func cover(_ symbol: String, _ title: String, _ text: String) -> some View { DeskEmpty(icon: symbol, title: title, detail: text, action: "Try Again", perform: restart).frame(maxHeight: .infinity).background(desk.surface) }
    }
}

/// One of Schoology's own pages. What is done on it is done on Schoology.
struct SchoolPageWindow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @State private var session: SchoolSession?
    var visit: SchoolVisit
    var body: some View {
        Group {
            if let session { Inside(session: session, visit: visit) }
            else { DeskEmpty(icon: "rectangle.portrait.and.arrow.right", title: "Not signed in on this Mac", detail: "Sign in to Schoology to see this page here.", action: "Open in Browser") { BrowserRouter.open(visit.url) {} } }
        }
        .frame(minWidth: 620, minHeight: 460).navigationTitle(visit.title.isEmpty ? "Schoology" : visit.title)
        .onAppear {
            guard session == nil, let r = model.school.reader, let w = r.webSession, let who = r.school else { return }
            let s = SchoolSession(site: SchoolSite(host: who.host), session: w); s.openOutside = { BrowserRouter.open($0) { model.showBrowserSettings() } }; s.open(visit.url); session = s
        }
        // Something may have been handed in on that page.
        .onDisappear { session?.close(); session = nil; if model.school.lastRead.map({ Date().timeIntervalSince($0) > 300 }) ?? true { Task { await model.school.read() } } }
    }
    private struct Inside: View {
        @Environment(\.desk) private var desk
        @ObservedObject var session: SchoolSession
        var visit: SchoolVisit
        var body: some View {
            VStack(spacing: 0) {
                WebBox(web: session.web)
                    .overlay {
                        if let p = session.problem { DeskEmpty(icon: "wifi.exclamationmark", title: p == .offline ? p.title : "The page didn't open", detail: p == .offline ? "Try again when you're back online." : "Try again, or open it in your browser.", action: "Try Again") { session.open(visit.url) }.frame(maxHeight: .infinity).background(desk.surface) }
                        // The address was a file and nothing else.
                        else if session.web.backForwardList.currentItem == nil, !session.isLoading, !session.files.files.isEmpty { DeskEmpty(icon: "doc", title: session.files.files.last?.lastPathComponent ?? "", detail: "").frame(maxHeight: .infinity).background(desk.surface) }
                    }
                if !session.files.files.isEmpty || session.files.isSaving { files }
            }
            .quickLookPreview(Bindable(session.files).shown, in: session.files.files)
            .toolbar {
                ToolbarItemGroup(placement: .navigation) {
                    Button { session.web.goBack() } label: { Label("Back", systemImage: "chevron.left") }.disabled(!session.web.canGoBack)
                    Button { session.web.goForward() } label: { Label("Forward", systemImage: "chevron.right") }.disabled(!session.web.canGoForward)
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    if session.isLoading { ProgressView().controlSize(.small) }
                    Button { session.web.url == nil ? session.open(visit.url) : { _ = session.web.reload() }() } label: { Label("Reload", systemImage: "arrow.clockwise") }.keyboardShortcut("r")
                    Button { BrowserRouter.open(session.web.url ?? visit.url) {} } label: { Label("Open in Browser", systemImage: "safari") }.help("Open in Browser")
                }
            }
        }
        private var files: some View {
            VStack(spacing: 0) {
                Divider()
                ForEach(session.files.files, id: \.self) { f in
                    HStack(spacing: 10) {
                        Image(systemName: "doc").foregroundStyle(desk.muted); Text(f.lastPathComponent).lineLimit(1).truncationMode(.middle); Spacer()
                        Button("Look") { session.files.shown = f }
                        Button("Open") { NSWorkspace.shared.open(f) }
                        Button("Save…") { save(f) }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 7)
                }
                if session.files.isSaving { HStack { ProgressView().controlSize(.small); Text("Downloading…").foregroundStyle(desk.muted); Spacer() }.padding(.horizontal, 14).padding(.vertical, 7) }
            }
            .font(desk.font(13)).background(desk.surface)
        }
        private func save(_ f: URL) {
            let p = NSSavePanel(); p.nameFieldStringValue = f.lastPathComponent; p.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            guard p.runModal() == .OK, let to = p.url else { return }
            do { if FileManager.default.fileExists(atPath: to.path) { _ = try FileManager.default.replaceItemAt(to, withItemAt: copy(f)) } else { try FileManager.default.copyItem(at: f, to: to) } } catch { NSAlert(error: error).runModal() }
        }
        /// `replaceItemAt` moves what it is given, and the original stays for another look.
        private func copy(_ f: URL) throws -> URL { let d = f.deletingLastPathComponent().appendingPathComponent(UUID().uuidString); try FileManager.default.copyItem(at: f, to: d); return d }
    }
}
