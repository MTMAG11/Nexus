import SwiftUI
import NexusCore

struct BookmarksPlace: Hashable {}

extension MobileModel {
    var bookmarks: [Bookmark] { data.preferences.bookmarks ?? [] }
    func isBookmarked(_ i: MaterialItem, _ p: FolderPlace) -> Bool { let id = Bookmark.id(i.url, folder: i.kind == "folder" ? i.folder : nil, school: p.school); return bookmarks.contains { $0.id == id } }
    func toggleBookmark(_ i: MaterialItem, _ p: FolderPlace) {
        let id = Bookmark.id(i.url, folder: i.kind == "folder" ? i.folder : nil, school: p.school), had = isBookmarked(i, p)
        change(had ? "Bookmark removed" : "Bookmarked") { d in
            var all = d.preferences.bookmarks ?? []; all.removeAll { $0.id == id }
            if !had { all.insert(Bookmark(id: id, title: i.title, url: i.url, kind: i.kind, courseID: p.course, school: p.school, folder: i.kind == "folder" ? i.folder : nil, color: i.color, path: p.path, addedAt: self.now), at: 0) }
            d.preferences.bookmarks = all.isEmpty ? nil : Array(all.prefix(Bookmark.limit))
        }
    }
}

struct BookmarksScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var page: SchoolLink?
    @State private var finding: String?
    var body: some View {
        let all = model.bookmarks
        List {
            ForEach(all) { b in row(b).listRowBackground(look.panel).listRowSeparatorTint(look.line).accessibilityIdentifier("bookmark-\(b.title)") }
                .onDelete { at in let gone = Set(at.map { all[$0].id }); model.change("Bookmark removed") { d in d.preferences.bookmarks?.removeAll { gone.contains($0.id) } } }
                .onMove { a, b in model.change("Moved") { $0.preferences.bookmarks?.move(fromOffsets: a, toOffset: b) } }
        }
        .listStyle(.insetGrouped).screen(look).navigationTitle("Bookmarks").navigationBarTitleDisplayMode(.inline)
        .overlay { if all.isEmpty { EmptyNote(symbol: "bookmark", title: "No bookmarks", text: "Hold a file, link or folder in a course to keep it here.") } }
        .toolbar { if all.count > 1 { EditButton() } }
        .sheet(item: $page) { SchoolPage(link: $0) }
    }
    @ViewBuilder private func row(_ b: Bookmark) -> some View {
        let item = MaterialItem(id: b.id, kind: b.kind, title: b.title, url: b.url, folder: b.folder, color: b.color)
        if b.kind == "folder", let c = b.courseID { NavigationLink(value: FolderPlace(course: c, school: b.school, folder: b.folder, path: b.path + [b.title], color: b.color)) { line(b, item) } }
        else if b.kind == "discussion" { NavigationLink(value: DiscussionPlace(url: b.url, title: b.title)) { line(b, item) } }
        else if let work = URL(string: b.url).flatMap(model.work(at:)) { NavigationLink(value: WorkEntry.Ref.assignment(work.id)) { line(b, item) } }
        else { Button { guard finding == nil else { return }; finding = b.id; Task { let u = await model.pages.address(of: item); finding = nil; if let u { if model.opensHere(u) { page = model.schoolLink(u, title: b.title) } else { await UIApplication.shared.open(u) } } } } label: { line(b, item) }.buttonStyle(.plain) }
    }
    private func line(_ b: Bookmark, _ i: MaterialItem) -> some View {
        let c = model.course(b.courseID)
        return HStack(spacing: 10) {
            Image(systemName: CourseMaterials.symbol(i)).foregroundStyle(b.kind == "folder" ? look.course(CourseMaterials.colors[b.color ?? ""] ?? "#8a8f98") : look.quiet).frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(b.title).foregroundStyle(look.ink).lineLimit(2)
                if let c { HStack(spacing: 6) { Circle().fill(look.course(c.colorHex)).frame(width: 8, height: 8); Text(([c.nickname ?? c.name] + b.path).joined(separator: " › ")).lineLimit(1).truncationMode(.middle) }.font(.footnote).foregroundStyle(look.quiet) }
            }
            Spacer(minLength: 0); if finding == b.id { ProgressView() }
        }
        .frame(minHeight: 40).contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
}

/// One's own words, and what Nexus can say about itself, all of it to be read before it goes anywhere. It goes where the student sends it.
struct ReportScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var said = ""
    @State private var along = true
    var body: some View {
        let facts = model.trouble, words = said.trimmingCharacters(in: .whitespacesAndNewlines), text = [words, along ? facts : ""].filter { !$0.isEmpty }.joined(separator: "\n\n")
        Form {
            Section { TextField("What happened, and what did you expect?", text: $said, axis: .vertical).lineLimit(5...12).accessibilityIdentifier("said") }
            Section { Toggle("Add this", isOn: $along); if along { Text(facts).font(.footnote).foregroundStyle(look.quiet).textSelection(.enabled).accessibilityIdentifier("facts") } } footer: { Text("Numbers and versions. No names, schoolwork or grades.") }
            Section { ShareLink(item: text) { Text("Send…") }.disabled(text.isEmpty).accessibilityIdentifier("send-report") }
        }
        .formScreen(look).navigationTitle("Report a problem").navigationBarTitleDisplayMode(.inline)
    }
}
extension MobileModel {
    var trouble: String {
        let a = book.current, b = Bundle.main.infoDictionary, v = ProcessInfo.processInfo.operatingSystemVersion, n = now, p = school.problem.map { x -> String in switch x { case .signedOut: "signed out"; case .offline: "offline"; default: "could not be read" } }
        let t = TroubleText.self
        return t.make(app: "for iPhone \(b?["CFBundleShortVersionString"] as? String ?? "") (\(b?["CFBundleVersion"] as? String ?? ""))", system: "iOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion), \(UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone")", accounts: book.accounts.count, kind: a.map { "\($0.kind)" }, data: data, store: home?.appendingPathComponent("nexus.sqlite"), more: [
            "Schoology: signed in \(t.yes(a?.webSession != nil)), calendar link \(t.yes(a?.usesFeed == true)), read \(t.ago(school.lastRead, now: n)), unfinished \(t.yes(school.isUnfinished)), problem: \(p ?? "none"), reads grades \(t.yes(a?.readsGrades == true))",
            "Sharing: \(sync.isOn ? sync.usesServer ? "server" : "folder" : "off"), last \(t.ago(sync.last, now: n)), other devices \(sync.report?.devices ?? 0), unreadable files \((sync.report?.damaged ?? 0) + (sync.report?.foreign ?? 0)), newer \(sync.report?.newer ?? 0), problem \(t.yes(sync.problem != nil))",
            "Theme: \(t.theme(data.preferences.look?.theme)), time zone: \(t.word(schoolZone.identifier)), Apple Calendar \(t.yes(apple.isAllowed && !apple.chosen.isEmpty)), text size \(t.word(UIApplication.shared.preferredContentSizeCategory.rawValue.replacing("UICTContentSizeCategory", with: "")))"])
    }
}
