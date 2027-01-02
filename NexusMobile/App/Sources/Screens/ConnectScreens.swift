import SwiftUI
import QuickLook
import NexusCore

struct SchoolLink: Identifiable { let id = UUID(); var url: URL; var title: String }

/// One line where it matters, only when something is wrong or happening.
struct ConnectionLine: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var signingIn = false
    var body: some View {
        Group {
            if model.school.isReading { HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Reading Schoology…") }.foregroundStyle(look.quiet).accessibilityElement(children: .combine) }
            else if let p = model.school.problem {
                VStack(alignment: .leading, spacing: 2) {
                    HStack { Text(p.title).fontWeight(.semibold).foregroundStyle(p == .offline ? look.quiet : look.warning); Spacer(); Button(p == .signedOut || p == .otherAccount ? "Sign in" : "Try again") { if p == .signedOut || p == .otherAccount { signingIn = true } else { Task { await model.readSchoology() } } }.fontWeight(.semibold).foregroundStyle(look.accent).frame(minWidth: 44, minHeight: 44) }
                    Text(p.text).foregroundStyle(look.quiet)
                }
            }
            else if model.school.isUnfinished, model.isConnected { Text("Not everything has been read yet. It goes on when you come back.").foregroundStyle(look.quiet) }
        }
        .font(.footnote).padding(.horizontal, 4).sheet(isPresented: $signingIn) { SignInScreen(again: model.book.current?.school) }.accessibilityIdentifier("connection")
    }
}

/// Signing in happens on the school's own page. Nexus learns only which account it was. For an account that is here already (`again`) the school's
/// page opens at once, with whatever the school and Google remember from last time; `setup` is what a Mac said.
struct SignInScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    var again: SyncAccount?
    var setup: SetupCode?
    /// After the account is open. Nothing here means: close.
    var next: (() -> Void)?
    @State private var going: Going?
    @State private var grades = true
    @State private var kept = false
    private struct Going { var id: UUID, page: SchoolSession, school: School, isNew: Bool }
    private var expected: SyncAccount? { setup?.account ?? again }
    var body: some View {
        Group {
            if let g = going { SignInPage(session: g.page, start: g.school, expected: expected, strict: setup != nil, grades: $grades, back: back, restart: { begin(g.school, fresh: true) }) { who in finish(who, g) }.id(g.id) }
            else if expected == nil { Form { SchoolPicker(quiet: look.quiet, wrong: look.danger, elsewhere: "It uses an address of its own, which Nexus cannot open yet. Your due dates can still come from the calendar link in Settings.") { begin($0, fresh: true) } } }
            else { Color.clear }
        }
        .formScreen(look).navigationTitle(again != nil ? "Sign in again" : "Sign in to Schoology").navigationBarTitleDisplayMode(.inline)
        .modifier(OwnBar(alone: setup == nil) { dismiss() })
        .onAppear { if going == nil, let e = expected { begin(School(host: e.host), fresh: false) } }
        .onDisappear { going?.page.close(); if !kept { discard() } }
    }
    /// A sign-in that was given up leaves nothing. One that belongs to an account stays with it.
    private func discard() { if let g = going, g.isNew { Task { await SchoolSession.forget(g.id) } }; going = nil }
    private func back() { going?.page.close(); discard(); if expected != nil { dismiss() } }
    private func begin(_ s: School, fresh: Bool) {
        going?.page.close(); discard()
        let mine = fresh ? nil : expected.flatMap { e in model.book.accounts.first { $0.school == e && $0.kind != .sample }?.webSession }, id = mine ?? UUID()
        let page = SchoolSession(site: SchoolSite(host: s.host), session: id, hostIsOpen: s.hostIsOpen && expected == nil); page.open(URL(string: s.start)!); going = Going(id: id, page: page, school: s, isNew: mine == nil)
    }
    private func finish(_ who: SyncAccount, _ g: Going) {
        guard !kept else { return }; kept = true
        SchoolList.add(g.school.hostIsOpen && who.host != School.common ? School(host: who.host) : g.school, .standard)
        let answer = again != nil ? model.book.accounts.first { $0.school == who }?.readsGrades ?? grades : grades
        let reading = Task { await model.connect(who, session: g.id, grades: answer) }
        if let next { Task { while model.data.syncLink?.account != who, !model.school.isReading { if reading.isCancelled { break }; try? await Task.sleep(for: .milliseconds(50)) }; next() } } else { dismiss() }
    }
}
/// A sheet of its own has a bar; a step of another one uses that one's.
private struct OwnBar: ViewModifier {
    var alone: Bool, cancel: () -> Void
    func body(content: Content) -> some View { if alone { NavigationStack { content.toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: cancel) } } } } else { content } }
}
private struct SignInPage: View {
    @Environment(\.look) private var look
    @ObservedObject var session: SchoolSession
    var start: School, expected: SyncAccount?, strict: Bool
    @Binding var grades: Bool
    var back: () -> Void, restart: () -> Void, done: (SyncAccount) -> Void
    @State private var took = false
    private var isOther: Bool { if let w = session.user, let e = expected { return w != e }; return false }
    var body: some View {
        VStack(spacing: 0) {
            if session.user == nil {
                HStack(spacing: 6) { Image(systemName: "lock.fill").font(.caption2).accessibilityHidden(true); Text(session.web.url?.host ?? session.site.host).lineLimit(1); if session.isLoading { ProgressView().controlSize(.mini) } }.font(.footnote).foregroundStyle(look.quiet).padding(.vertical, 6)
                ZStack { WebBox(web: session.web).ignoresSafeArea(.container, edges: .bottom); if session.problem != nil || session.refusedByGoogle { trouble.frame(maxWidth: .infinity, maxHeight: .infinity).background(look.ground) } }
            } else { signedIn }
        }
        .onChange(of: session.user) { _, w in if let w, w == expected, !strict, !took { took = true; done(w) } }        // the same person again: nothing to ask
    }
    @ViewBuilder private var trouble: some View {
        if session.refusedByGoogle { EmptyNote(symbol: "hand.raised", title: "Google does not allow signing in here", text: "For this account Google wants its own app or browser. Your due dates can still come from the calendar link in Settings.", action: ("Back", back)) }
        else if let p = session.problem { EmptyNote(symbol: "wifi.exclamationmark", title: p == .offline ? p.title : "The school’s page did not open", text: p == .offline ? "Signing in needs a connection." : "Try again, or go back and check the school.", action: ("Try again", { session.open(URL(string: start.start)!) })) }
    }
    /// The school's page has done its part and is as wide as a desk: what is asked next is asked here.
    private var signedIn: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer()
            Image(systemName: isOther ? "person.crop.circle.badge.questionmark" : "checkmark.circle").font(.system(size: 44)).foregroundStyle(isOther ? look.warning : look.positive).accessibilityHidden(true)
            Text(isOther ? "That is a different account" : "You’re signed in").font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
            if isOther {
                Text(strict ? "Your Mac uses another Schoology account. Sign in here with that one." : "This is not the account that was open here. Its data stays as it is.").foregroundStyle(look.quiet)
                Spacer()
                Button { restart() } label: { Text("Sign in as someone else").frame(maxWidth: .infinity, minHeight: 38).foregroundStyle(look.onAccent) }.buttonStyle(.borderedProminent).accessibilityIdentifier("other-person")
                if !strict { Button { session.user.map(done) } label: { Text("Open it as another account").frame(maxWidth: .infinity, minHeight: 38) }.buttonStyle(.bordered).accessibilityIdentifier("add-person") }
            } else {
                Toggle("Read my grades too", isOn: $grades).accessibilityIdentifier("with-grades")
                Spacer()
                Button { if !took { took = true; session.user.map(done) } } label: { Text("Continue").frame(maxWidth: .infinity, minHeight: 38).foregroundStyle(look.onAccent) }.buttonStyle(.borderedProminent).disabled(took).accessibilityIdentifier("read-now")
            }
        }.padding(24)
    }
}

/// One of Schoology's own pages, for what Nexus leaves to Schoology: handing in, discussions, tests, messages, files.
struct SchoolPage: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var session: SchoolSession?
    var link: SchoolLink
    var body: some View {
        NavigationStack {
            Group {
                if let session { PageBody(session: session) }
                else { EmptyNote(symbol: "rectangle.portrait.and.arrow.right", title: model.book.current?.kind == .sample ? "This is sample data" : "Not signed in on this phone", text: model.book.current?.kind == .sample ? "With your own account, this page opens here." : "Open it in your browser, or sign in from Settings to see it here.", action: model.book.current?.kind == .sample ? nil : ("Open in browser", { openURL(link.url); dismiss() })) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).screen(look).navigationTitle(link.title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                if model.book.current?.kind != .sample { ToolbarItem(placement: .topBarTrailing) { Button { openURL(session?.web.url ?? link.url) } label: { Image(systemName: "safari") }.accessibilityLabel("Open in browser") } }
            }
        }
        .onAppear {
            guard session == nil, let a = model.book.current, let id = a.webSession, let who = a.school else { return }
            let s = SchoolSession(site: SchoolSite(host: who.host), session: id); s.openOutside = { openURL($0) }; s.open(link.url); session = s
        }
        .onDisappear { session?.close(); session = nil; Task { await model.readAfterVisiting() } }
    }
    private struct PageBody: View {
        @Environment(\.look) private var look
        @Environment(\.dismiss) private var dismiss
        @ObservedObject var session: SchoolSession
        var body: some View {
            WebBox(web: session.web).overlay(alignment: .top) { if session.isLoading || session.files.isSaving { ProgressView().padding(8).background(look.panel, in: Circle()).padding(8) } }
                .overlay { if let p = session.problem { VStack(spacing: 10) { EmptyNote(symbol: "wifi.exclamationmark", title: p.title, text: p.text, action: ("Try again", { session.web.reload() })) }.frame(maxWidth: .infinity, maxHeight: .infinity).background(look.ground) } }
                .quickLookPreview(Bindable(session.files).shown, in: session.files.files)
                // The address was a file and nothing else: with the file goes the empty page it came through.
                .onChange(of: session.files.shown) { was, now in if was != nil, now == nil, session.web.backForwardList.currentItem == nil { dismiss() } }
        }
    }
}
extension MobileModel {
    /// Something may have been handed in on that page. Read again, but not every time a page is glanced at.
    func readAfterVisiting() async { if let last = school.lastRead, now.timeIntervalSince(last) < 300 { return }; if book.current?.webSession != nil { await readSchoology() } }
}
