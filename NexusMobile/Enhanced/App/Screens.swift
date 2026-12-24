import SwiftUI
import WebKit
import QuickLook

private struct Web: UIViewRepresentable { let web: WKWebView; func makeUIView(context: Context) -> WKWebView { web }; func updateUIView(_ v: WKWebView, context: Context) {} }

struct RootView: View {
    @Environment(SchoolBrowser.self) private var browser
    var body: some View { if browser.school == nil { ChooseSchool() } else { Schoology() } }
}

private struct ChooseSchool: View {
    @Environment(SchoolBrowser.self) private var browser
    @State private var typed = ""
    var body: some View {
        NavigationStack {
            Form {
                Section { TextField("yourschool.schoology.com", text: $typed).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.go).onSubmit(go).accessibilityIdentifier("school") } header: { Text("Your school's Schoology address") } footer: { Text("You sign in on your school's own page. Nexus never sees your password.") }
                Section { Button("Continue", action: go).disabled(SchoolBrowser.address(typed) == nil) }
                Section { Text("Settings, Apps, Safari, Extensions, Nexus Extension, then allow schoology.com.") } header: { Text("Or use it in Safari") }
            }.navigationTitle("Nexus for Schoology").navigationBarTitleDisplayMode(.inline)
        }
    }
    private func go() { if let u = SchoolBrowser.address(typed) { Task { await browser.open(school: u) } } }
}

/// The page, and one bar. The page takes the whole screen above it, on the theme's own ground.
private struct Schoology: View {
    @Environment(SchoolBrowser.self) private var browser
    @State private var leaving = false
    private static let tabs = [("home", "Today", "sun.max"), ("courses", "Courses", "books.vertical"), ("calendar", "Calendar", "calendar"), ("grades", "Grades", "chart.bar")]
    var body: some View {
        @Bindable var b = browser
        let ground = browser.ground.map { Color(uiColor: $0) } ?? Color(.systemBackground), dark = browser.ground.map(isDark)
        VStack(spacing: 0) {
            if browser.loading { ProgressView().progressViewStyle(.linear).frame(height: 2) }
            ZStack { if let w = browser.web { Web(web: w).ignoresSafeArea(.container, edges: .horizontal) }
                if let p = browser.problem { ContentUnavailableView { Label("Schoology did not open", systemImage: "wifi.slash") } description: { Text(p) } actions: { Button("Try again") { browser.show("home") }.buttonStyle(.borderedProminent) }.background(ground) } }
            HStack(spacing: 0) {
                ForEach(Self.tabs, id: \.0) { id, name, icon in item(name, icon, on: browser.view == id) { browser.show(id) } }
                Menu {
                    Button("Search", systemImage: "magnifyingglass") { browser.show("search") }
                    Button("Assignments", systemImage: "checklist") { browser.show("assignments") }
                    Button("Bookmarks", systemImage: "bookmark") { browser.show("library") }
                    Button("Nexus settings", systemImage: "gearshape") { browser.show("settings") }
                    Divider()
                    Button("Schoology home", systemImage: "house") { browser.showOriginal() }
                    if browser.canGoBack { Button("Back", systemImage: "chevron.left") { browser.web?.goBack() } }
                    Button("Reload", systemImage: "arrow.clockwise") { browser.web?.reload() }
                    if let u = browser.url, u.scheme == "https" {
                        Button("Open in Safari", systemImage: "safari") { UIApplication.shared.open(u) }
                    }
                    Divider()
                    Button("Sign out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) { leaving = true }
                } label: { label("More", "ellipsis", on: false) }.buttonStyle(BarButton()).accessibilityLabel("More")
            }.padding(.top, 4).background(ground)
        }
        .background(ground.ignoresSafeArea()).environment(\.colorScheme, dark == true ? .dark : .light).statusBarHidden(false)
        .preferredColorScheme(dark.map { $0 ? .dark : .light }).quickLookPreview($b.file)
        .alert("Sign out of Schoology?", isPresented: $leaving) { Button("Sign out", role: .destructive) { Task { await browser.leave() } }; Button("Cancel", role: .cancel) {} } message: { Text("Your notes, grade history and look stay on this phone for when you sign in again.") }
        .overlay(alignment: .top) { if let p = browser.extensionProblem { Text("Nexus: " + p).font(.footnote).padding(8).background(.thinMaterial).accessibilityIdentifier("extension-problem") } }
    }
    private func item(_ n: String, _ i: String, on: Bool, _ act: @escaping () -> Void) -> some View { Button(action: act) { label(n, i, on: on) }.buttonStyle(BarButton()).accessibilityIdentifier("tab-\(n)").accessibilityAddTraits(on ? .isSelected : []) }
    private func label(_ n: String, _ i: String, on: Bool) -> some View { VStack(spacing: 3) { Image(systemName: i).font(.system(size: 20)).frame(height: 24); Text(n).font(.caption2) }.foregroundStyle(on ? Color.accentColor : Color.secondary).frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle()) }
    private func isDark(_ c: UIColor) -> Bool { var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0; c.getRed(&r, green: &g, blue: &b, alpha: &a); return 0.3 * r + 0.59 * g + 0.11 * b < 0.45 }
}

/// Drawn here, so that Button Shapes in Settings does not put a blob behind each part of the bar.
private struct BarButton: ButtonStyle { func makeBody(configuration c: Configuration) -> some View { c.label.opacity(c.isPressed ? 0.5 : 1) } }
