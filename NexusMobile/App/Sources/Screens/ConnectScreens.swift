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
        }
        .font(.footnote).padding(.horizontal, 4).sheet(isPresented: $signingIn) { SignInScreen() }.accessibilityIdentifier("connection")
    }
}

/// Signing in happens on the school's own page. Nexus learns only which account it was.
struct SignInScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var bad = false
    @State private var session: (id: UUID, page: SchoolSession)?
    @State private var grades = true
    @State private var kept = false
    var body: some View {
        NavigationStack {
            Group {
                if let s = session { SignInPage(session: s.page, grades: $grades, useLink: { self.session = nil }) { who in kept = true; dismiss(); Task { await model.connect(who, session: s.id, grades: grades) } } }
                else {
                    Form {
                        Section {
                            TextField("school.schoology.com", text: $address).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL).submitLabel(.go).onSubmit(open).accessibilityIdentifier("school-address")
                            if bad { Text("Enter the address you use for Schoology. It ends in schoology.com.").font(.footnote).foregroundStyle(look.danger) }
                        } header: { Text("Your school’s Schoology address") } footer: { Text("You sign in on your school’s own page. Nexus never sees your password, and what it reads stays on this phone.\n\nEarly version: this has been tried only with an invented school. Some schools’ sign-in may refuse to open inside an app; the calendar link in Settings works without signing in.") }
                        Section { Button("Continue", action: open).accessibilityIdentifier("continue") }
                    }
                }
            }
            .formScreen(look).navigationTitle("Connect Schoology").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .onAppear { if address.isEmpty, let h = model.book.current?.school?.host, model.book.current?.kind == .school { address = h == SchoolSite.labHost ? "lab" : h } }
        .onDisappear { if !kept, let id = session?.id { session = nil; Task { await SchoolSession.forget(id) } } }
    }
    private func open() {
        guard let site = SchoolSite(typed: address) else { bad = true; return }
        bad = false; let id = UUID(), page = SchoolSession(site: site, session: id); page.open("home"); session = (id, page)
    }
}
private struct SignInPage: View {
    @Environment(\.look) private var look
    @ObservedObject var session: SchoolSession
    @Binding var grades: Bool
    var useLink: () -> Void, done: (SyncAccount) -> Void
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) { Image(systemName: "lock.fill").font(.caption2); Text(session.web.url?.host ?? session.site.host).lineLimit(1); if session.isLoading { ProgressView().controlSize(.mini) } }.font(.footnote).foregroundStyle(look.quiet).padding(.vertical, 6)
            WebBox(web: session.web)
            VStack(alignment: .leading, spacing: 10) {
                if session.refusedByGoogle { Text("Google does not allow signing in inside other apps").font(.headline); Text("That is Google’s decision and Nexus respects it. The calendar link in Settings works without signing in.").font(.subheadline).foregroundStyle(look.quiet); Button("Back", action: useLink) }
                else if let p = session.problem { Text(p.title).font(.headline); Text(p.text).font(.subheadline).foregroundStyle(look.quiet); Button("Try again") { session.open("home") } }
                else if let who = session.user {
                    Text("You are signed in").font(.headline)
                    Toggle("Also read my grades", isOn: $grades)
                    Button { done(who) } label: { Text("Read my schoolwork").frame(maxWidth: .infinity, minHeight: 34).foregroundStyle(look.onAccent) }.buttonStyle(.borderedProminent).accessibilityIdentifier("read-now")
                }
            }
            .padding(session.user != nil || session.problem != nil || session.refusedByGoogle ? 16 : 0).background(look.panel)
        }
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
        .onDisappear { Task { await model.readAfterVisiting() } }
    }
    private struct PageBody: View {
        @Environment(\.look) private var look
        @ObservedObject var session: SchoolSession
        var body: some View {
            WebBox(web: session.web).overlay(alignment: .top) { if session.isLoading { ProgressView().padding(8).background(look.panel, in: Circle()).padding(8) } }
                .overlay { if let p = session.problem { VStack(spacing: 10) { EmptyNote(symbol: "wifi.exclamationmark", title: p.title, text: p.text, action: ("Try again", { session.web.reload() })) }.frame(maxWidth: .infinity, maxHeight: .infinity).background(look.ground) } }
                .quickLookPreview($session.file)
        }
    }
}
extension MobileModel {
    /// Something may have been handed in on that page. Read again, but not every time a page is glanced at.
    func readAfterVisiting() async { if let last = school.lastRead, now.timeIntervalSince(last) < 300 { return }; if book.current?.webSession != nil { await readSchoology() } }
}
