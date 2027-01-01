import SwiftUI
import NexusCore

private extension View {
    #if os(iOS)
    func schoolName() -> some View { textContentType(.organizationName).textInputAutocapitalization(.words) }
    func webAddress() -> some View { keyboardType(.URL).textContentType(.URL).textInputAutocapitalization(.never) }
    #else
    func schoolName() -> some View { self }
    func webAddress() -> some View { self }
    #endif
}

/// Finding one's school by name, city or postal code, with Schoology's own search. The same in Nexus Mobile and Enhanced Schoology.
/// Goes inside a Form.
struct SchoolPicker: View {
    var quiet: Color = .secondary, wrong: Color = .red
    /// A school at an address of its own cannot be opened. An app that has another way for it says so.
    var elsewhere = "It uses an address of its own, which Nexus cannot open yet."
    var choose: (School) -> Void

    private enum State_ { case idle, found([School]), none, silent }
    @State private var typed = ""
    @State private var state = State_.idle
    @State private var isSearching = false
    /// What the answer on the screen is for: coming back to this page asks nothing again.
    @State private var answered: String?
    @State private var used = SchoolList.read(.standard)
    @State private var address = ""
    @State private var showsAddress = false
    @State private var badAddress = false
    @FocusState private var searching: Bool

    /// Tests ask the invented school on this Mac.
    static var place: URL {
        #if DEBUG
        let a = ProcessInfo.processInfo.arguments; if let i = a.firstIndex(of: "-schoolsearch"), a.indices.contains(i + 1), let u = URL(string: a[i + 1]) { return u }
        #endif
        return URL(string: "https://app.schoology.com")!
    }
    var body: some View {
        SwiftUI.Section {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(quiet).accessibilityHidden(true)
                TextField("School name, city or ZIP", text: $typed).autocorrectionDisabled().schoolName().submitLabel(.search).focused($searching).accessibilityIdentifier("school-search")
                if isSearching { ProgressView().controlSize(.small) }
                else if !typed.isEmpty { Button { typed = ""; searching = true } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(quiet).frame(width: 32, height: 32) }.buttonStyle(.plain).accessibilityLabel("Clear") }
            }
            if let host = typedHost { row(School(host: host)) }
            switch state {
            case .found(let all): ForEach(all) { row($0) }
            case .none: Text("No school was found. Try fewer words, or the ZIP code.").font(.subheadline).foregroundStyle(quiet).accessibilityIdentifier("no-schools")
            case .silent: Text("The school search did not answer. You can still choose your school on Schoology’s page.").font(.subheadline).foregroundStyle(quiet).accessibilityIdentifier("search-silent"); theirs
            case .idle: EmptyView()
            }
        } header: { Text("Find your school") }
        .task(id: typed) { await search() }
        .onAppear { if used.isEmpty { searching = true } }
        if typed.isEmpty, !used.isEmpty {
            SwiftUI.Section("Used before") { ForEach(used) { row($0) }.onDelete { for i in $0 { SchoolList.remove(used[i], .standard) }; used = SchoolList.read(.standard) } }
        }
        SwiftUI.Section("Not there?") {
            if case .silent = state {} else { theirs }
            #if os(iOS)
            Button("My school gave me a QR code") { choose(.withCard) }.accessibilityIdentifier("school-card")
            #endif
            if showsAddress {
                TextField("school.schoology.com", text: $address).webAddress().autocorrectionDisabled().submitLabel(.go).onSubmit(go).accessibilityIdentifier("school-address")
                if badAddress { Text("That is not a Schoology address. It ends in schoology.com.").font(.footnote).foregroundStyle(wrong) }
                Button("Continue", action: go).disabled(address.isEmpty).accessibilityIdentifier("continue")
            } else { Button("I know its Schoology address") { showsAddress = true }.accessibilityIdentifier("type-address") }
        }
    }
    private var theirs: some View { Button("Choose on Schoology’s page") { choose(.onTheirPage) }.accessibilityIdentifier("their-page") }
    /// Someone who knows the address may well type or paste it where the name goes.
    private var typedHost: String? { typed.lowercased().contains("schoology.com") ? School.host(typed: typed) : nil }
    private func row(_ s: School) -> some View {
        Button { pick(s) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(s.name).foregroundStyle(s.elsewhere == nil ? AnyShapeStyle(.foreground) : AnyShapeStyle(quiet))
                if !s.place.isEmpty { Text(s.place).font(.footnote).foregroundStyle(quiet) }
                if s.elsewhere != nil { Text(elsewhere).font(.footnote).foregroundStyle(quiet) }
            }.frame(maxWidth: .infinity, minHeight: 36, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(s.elsewhere != nil).accessibilityIdentifier("school-\(s.name)")
    }
    private func pick(_ s: School) { searching = false; choose(s) }
    private func go() { guard let h = School.host(typed: address) else { badAddress = true; return }; badAddress = false; pick(School(host: h)) }
    private func search() async {
        guard typedHost == nil, let words = SchoolSearch.words(typed) else { state = .idle; answered = nil; return }
        guard words != answered, (try? await Task.sleep(for: .milliseconds(500))) != nil else { return }
        // What was found before stays until there is something newer. The wheel stops whichever way this ends: left turning behind the next page, it kept the app busy.
        isSearching = true; defer { isSearching = false }
        do {
            let all = try await SchoolSearch.find(words, at: Self.place); try Task.checkCancellation()
            state = all.isEmpty ? .none : .found(all); answered = words
            AccessibilityNotification.Announcement(all.isEmpty ? "No school was found" : "\(all.count) schools").post()
        } catch { if !Task.isCancelled { state = .silent; answered = nil } }        // typing on ends the search before; that is no failure
    }
}
