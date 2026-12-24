import SwiftUI
import WebKit
import QuickLook
import NexusCore

private struct Web: UIViewRepresentable { let web: WKWebView; func makeUIView(context: Context) -> WKWebView { web }; func updateUIView(_ v: WKWebView, context: Context) {} }

struct RootView: View {
    @Environment(SchoolBrowser.self) private var browser
    var body: some View { if browser.place == nil { ChooseSchool() } else { Schoology() } }
}

private struct ChooseSchool: View {
    @Environment(SchoolBrowser.self) private var browser
    var body: some View {
        NavigationStack {
            Form {
                SchoolPicker { s in Task { await browser.add(s) } }
                Section("Or use it in Safari") { Text("Settings › Apps › Safari › Extensions › Nexus Extension. Turn it on and allow schoology.com.").font(.subheadline) }
            }.navigationTitle("Nexus for Schoology").navigationBarTitleDisplayMode(.inline)
        }
    }
}

/// The page, and one bar. The page takes the whole screen above it, on the theme's own ground.
private struct Schoology: View {
    @Environment(SchoolBrowser.self) private var browser
    @State private var showsAccounts = false
    private static let tabs = [("home", "Today", "sun.max"), ("courses", "Courses", "books.vertical"), ("calendar", "Calendar", "calendar"), ("grades", "Grades", "chart.bar")]
    var body: some View {
        @Bindable var b = browser
        @Bindable var f = browser.files
        let ground = browser.ground.map { Color(uiColor: $0) } ?? Color(.systemBackground), dark = browser.ground.map(isDark), at = browser.at
        VStack(spacing: 0) {
            // A page of Schoology's own: the way back, and what it is. Signing in: the way back, and another account.
            if browser.hasPage, at == .signingIn || at == .page && browser.canGoBack { PageBar(signingIn: at == .signingIn, accounts: { showsAccounts = true }) }
            ZStack {
                if let w = browser.web { Web(web: w).id(ObjectIdentifier(w)).ignoresSafeArea(.container, edges: .horizontal) }
                if !browser.hasPage {
                    Group {
                        if let p = browser.problem { ContentUnavailableView { Label("Schoology did not open", systemImage: "wifi.slash") } description: { Text(p.words) } actions: { Button("Try again") { browser.again() }.buttonStyle(.borderedProminent) } }
                        else { VStack(spacing: 12) { ProgressView(); Text("Opening Schoology").foregroundStyle(.secondary) }.accessibilityElement(children: .combine) }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity).background(ground)
                }
            }
            .overlay(alignment: .top) { if browser.loading, browser.hasPage { ProgressView().progressViewStyle(.linear).frame(height: 2).accessibilityLabel("Loading") } }
            .overlay(alignment: .bottom) { if browser.hasPage, let p = browser.problem { Notice(problem: p) } else if browser.files.isSaving { Label("Getting the file", systemImage: "arrow.down.circle").font(.footnote).padding(.horizontal, 12).padding(.vertical, 8).background(.regularMaterial, in: Capsule()).padding(8) } }
            if at != .signingIn || !browser.hasPage { bar.background(ground) }
        }
        .background(ground.ignoresSafeArea()).environment(\.colorScheme, dark == true ? .dark : .light)
        .ignoresSafeArea(.keyboard)            // the page makes its own room for the keyboard; the bar stays under it
        .preferredColorScheme(dark.map { $0 ? .dark : .light }).quickLookPreview($f.shown, in: browser.files.files)
        .sheet(isPresented: $showsAccounts) { Accounts() }
        .alert("You already use this account here", isPresented: Binding { b.twin != nil } set: { if !$0 { b.twin = nil } }, presenting: browser.twin) { t in Button("Open it") { Task { await browser.use(t) } } } message: { _ in Text("Your notes and grade history are in it.") }
        .alert("That is a different account", isPresented: $b.stranger) { Button("Sign in as \(browser.place?.name ?? "before")") { Task { await browser.signOut() } }; Button("Add it as another account") { Task { await browser.addStranger() } } } message: { Text("What Nexus recorded here belongs to the first one.") }
        .overlay(alignment: .top) { if let p = browser.extensionProblem { Text("Nexus: " + p).font(.footnote).padding(8).background(.thinMaterial).accessibilityIdentifier("extension-problem") } }
    }
    private var bar: some View {
        HStack(spacing: 0) {
            ForEach(Self.tabs, id: \.0) { id, name, icon in item(name, icon, on: browser.view == id) { browser.show(id) } }
            Menu {
                Button("Search", systemImage: "magnifyingglass") { browser.show("search") }
                Button("Assignments", systemImage: "checklist") { browser.show("assignments") }
                Button("Bookmarks", systemImage: "bookmark") { browser.show("library") }
                Button("Nexus settings", systemImage: "gearshape") { browser.show("settings") }
                Section("Schoology") {
                    Button("Schoology home", systemImage: "house") { browser.original() }
                    Button("Messages", systemImage: "envelope") { browser.original("messages") }
                    Button("Notifications", systemImage: "bell") { browser.original("home/notifications") }
                }
                Section {
                    Button("Reload", systemImage: "arrow.clockwise") { browser.again() }
                    if let u = browser.url, u.scheme == "https" { Button("Open in Safari", systemImage: "safari") { UIApplication.shared.open(u) } }
                    Button("Accounts", systemImage: "person.crop.circle") { showsAccounts = true }
                }
            } label: { label("More", "ellipsis", on: false) }.menuOrder(.fixed).buttonStyle(BarButton()).accessibilityLabel("More")
        }.padding(.top, 4)
    }
    private func item(_ n: String, _ i: String, on: Bool, _ act: @escaping () -> Void) -> some View { Button(action: act) { label(n, i, on: on) }.buttonStyle(BarButton()).accessibilityIdentifier("tab-\(n)").accessibilityAddTraits(on ? .isSelected : []) }
    private func label(_ n: String, _ i: String, on: Bool) -> some View { VStack(spacing: 3) { Image(systemName: i).font(.system(size: 20)).frame(height: 24); Text(n).font(.caption2) }.foregroundStyle(on ? Color.accentColor : Color.secondary).frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle()) }
    private func isDark(_ c: UIColor) -> Bool { var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0; c.getRed(&r, green: &g, blue: &b, alpha: &a); return 0.3 * r + 0.59 * g + 0.11 * b < 0.45 }
}

private struct PageBar: View {
    @Environment(SchoolBrowser.self) private var browser
    var signingIn: Bool, accounts: () -> Void
    var body: some View {
        HStack(spacing: 4) {
            Button { browser.web?.goBack() } label: { Image(systemName: "chevron.left").font(.body.weight(.semibold)).frame(width: 44, height: 44) }.opacity(browser.canGoBack ? 1 : 0).disabled(!browser.canGoBack).accessibilityLabel("Back").accessibilityIdentifier("page-back")
            Text(signingIn ? "Sign in" : name).font(.headline).lineLimit(1).frame(maxWidth: .infinity)
            if signingIn { Button("Accounts", systemImage: "person.crop.circle", action: accounts).labelStyle(.iconOnly).font(.title3).frame(width: 44, height: 44) } else { Color.clear.frame(width: 44, height: 44) }
        }.padding(.horizontal, 4)
    }
    /// Schoology ends every title with its own name.
    private var name: String { let t = browser.title.replacingOccurrences(of: #"\s*[|\-–]\s*Schoology\s*$"#, with: "", options: .regularExpression); return t.isEmpty ? "Schoology" : t }
}

private struct Notice: View {
    @Environment(SchoolBrowser.self) private var browser
    var problem: SchoolBrowser.Problem
    var body: some View {
        HStack(spacing: 12) {
            Text(problem.words).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
            switch problem {
            case .offline, .page: Button("Try again") { browser.again() }.font(.subheadline.weight(.semibold))
            case .google: if let u = browser.place?.base { Button("Open Safari") { UIApplication.shared.open(u) }.font(.subheadline.weight(.semibold)) }
            case .file, .unsent: EmptyView()
            }
            Button { browser.dismissProblem() } label: { Image(systemName: "xmark").frame(width: 32, height: 32) }.accessibilityLabel("Close")
        }.padding(.leading, 14).padding(.trailing, 6).padding(.vertical, 6).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12)).padding(10).accessibilityIdentifier("notice")
    }
}

private struct Accounts: View {
    @Environment(SchoolBrowser.self) private var browser
    @Environment(\.dismiss) private var dismiss
    @State private var leaving = false
    @State private var removing: Place?
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(browser.book.all) { p in
                        Button { dismiss(); Task { await browser.change(to: p.id) } } label: {
                            HStack { VStack(alignment: .leading, spacing: 2) { Text(p.title); if let s = under(p) { Text(s).font(.footnote).foregroundStyle(.secondary) } }; Spacer(); if p.id == browser.place?.id { Image(systemName: "checkmark").foregroundStyle(.tint) } }.contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityIdentifier("place-\(p.user ?? "new")").accessibilityAddTraits(p.id == browser.place?.id ? .isSelected : [])
                            .swipeActions { Button("Remove") { removing = p }.tint(.red) }
                    }
                    NavigationLink("Add an account") { Form { SchoolPicker { s in dismiss(); Task { await browser.add(s) } } }.navigationTitle("Add an account").navigationBarTitleDisplayMode(.inline) }
                }
                if let p = browser.place {
                    Section {
                        if p.user != nil { Button("Sign out") { leaving = true } }
                        Button("Remove from this iPhone", role: .destructive) { removing = p }
                    }
                }
            }
            .navigationTitle("Accounts").navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .alert("Sign out of Schoology?", isPresented: $leaving) { Button("Sign out", role: .destructive) { dismiss(); Task { await browser.signOut() } }; Button("Cancel", role: .cancel) {} } message: { Text("Your notes, grade history and look stay on this iPhone for when you sign in again.") }
            .alert("Remove \(removing?.title ?? "")?", isPresented: Binding { removing != nil } set: { if !$0 { removing = nil } }, presenting: removing) { p in Button("Remove", role: .destructive) { dismiss(); Task { await browser.remove(p) } }; Button("Cancel", role: .cancel) {} } message: { _ in Text("This deletes the notes, grade history and settings Nexus recorded for it in this app. It cannot be undone. Nexus settings can make a backup first. Schoology itself is not changed.") }
        }
    }
    /// Two people of one school, or one person at two: say what tells them apart.
    private func under(_ p: Place) -> String? { p.user == nil ? "Not signed in yet" : p.name != nil ? p.school.name : browser.book.all.filter { $0.title == p.title }.count > 1 ? "Schoology number \(p.user!)" : nil }
}

/// Drawn here, so that Button Shapes in Settings does not put a blob behind each part of the bar.
private struct BarButton: ButtonStyle { func makeBody(configuration c: Configuration) -> some View { c.label.opacity(c.isPressed ? 0.5 : 1) } }
