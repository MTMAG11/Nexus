import SwiftUI
import PhotosUI
import NexusCore

struct CoursesScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dynamicTypeSize) private var type
    @State private var path = NavigationPath()
    @State private var editing: Course?
    @State private var page: SchoolLink?
    @State private var query = ""

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                let isBusy = model.courses.contains { next($0) != nil }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: type.isAccessibilitySize ? 300 : 158), spacing: 14, alignment: .top)], spacing: 14) {
                    ForEach(model.courses) { c in
                        NavigationLink(value: c.id) { CourseCard(course: c, next: next(c), isBusy: isBusy) }.buttonStyle(.plain).accessibilityIdentifier("course-\(c.name)")
                            .contextMenu {
                                Button("Customize", systemImage: "paintbrush") { editing = c }
                                Button(c.pinned == true ? "Unpin" : "Pin first", systemImage: c.pinned == true ? "pin.slash" : "pin") { withAnimation { edit(c) { $0.pinned = c.pinned == true ? nil : true } } }
                                Button("Hide", systemImage: "eye.slash") { withAnimation { _ = model.change("Hidden: \(c.nickname ?? c.name)") { d in if let i = d.courses.firstIndex(where: { $0.id == c.id }) { d.courses[i].hidden = true } } } }
                            }
                    }
                }
                .padding(16)
                if let host = model.data.syncLink?.account.host { HStack(spacing: 8) { ForEach([("Groups", "person.3", "groups"), ("Resources", "tray.full", "resources")], id: \.2) { t in
                    Button { if let u = URL(string: "https://\(host)/\(t.2)") { page = model.schoolLink(u, title: t.0) } } label: { Label(t.0, systemImage: t.1).font(.subheadline).foregroundStyle(look.quiet).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityIdentifier("open-\(t.2)")
                } }.padding(.horizontal, 16) }
                if !model.bookmarks.isEmpty { NavigationLink(value: BookmarksPlace()) { Label("Bookmarks", systemImage: "bookmark").font(.subheadline).foregroundStyle(look.quiet).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityIdentifier("open-bookmarks") }
                let hidden = model.data.courses.filter { $0.hidden == true && !$0.archived }
                if !hidden.isEmpty { Menu("\(hidden.count) hidden") { ForEach(hidden) { c in Button("Show \(c.nickname ?? c.name)") { withAnimation { edit(c) { $0.hidden = nil } } } } }.font(.footnote).frame(minHeight: 44) }
            }
            .overlay { if model.courses.isEmpty { EmptyNote(symbol: "books.vertical", title: "No courses yet", text: "They appear once Schoology has been read, or when another of your devices shares them.") } }
            .overlay { if query.count > 1 { List { MaterialsFound(query: query) { u, t in if model.opensHere(u) { page = model.schoolLink(u, title: t) } else { UIApplication.shared.open(u) } }.id(query) }
                .listStyle(.insetGrouped).screen(look).overlay { if model.pages.find(query).isEmpty { ContentUnavailableView.search(text: query) } } } }
            .refreshable { await Task { await model.readSchoology() }.value }      // its own: leaving the page does not stop it
            .screen(look).navigationTitle("Courses").navigationBarTitleDisplayMode(.inline).workDestinations()
            .searchable(text: $query, prompt: "Find a file, link or folder")
            .toolbar { if !model.grades.isEmpty { ToolbarItem(placement: .topBarTrailing) { GradeEye().foregroundStyle(look.ink) } }; ToolbarItem(placement: .topBarTrailing) { NavigationLink("GPA") { GPAScreen() }.foregroundStyle(look.ink).accessibilityIdentifier("open-gpa") } }
            // One course is not another: without an identity of its own, a course opened over a course kept the first one's folders (2026-12-27).
            .navigationDestination(for: UUID.self) { CourseScreen(id: $0).id($0) }
        }
        .sheet(item: $editing) { CourseEditor(base: $0) }.sheet(item: $page) { SchoolPage(link: $0) }
        .onChange(of: model.courseToOpen, initial: true) { if let c = model.courseToOpen { query = ""; path = NavigationPath([c]); model.courseToOpen = nil } }
    }
    private func edit(_ c: Course, _ body: @escaping (inout Course) -> Void) { model.change { d in if let i = d.courses.firstIndex(where: { $0.id == c.id }) { body(&d.courses[i]) } } }
    private func next(_ c: Course) -> WorkEntry? { WorkList.groups(model.work, courseID: c.id, now: model.now, calendar: model.calendar).first { [.starred, .overdue, .today, .tomorrow, .week, .later].contains($0.kind) }?.items.first }
}

private struct CourseCard: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    /// `isBusy`: some course has work to show, so all keep room for two lines of it.
    var course: Course, next: WorkEntry?, isBusy = true
    var body: some View {
        Panel(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                CourseArt(course: course).frame(height: 74).clipped().overlay(alignment: .topTrailing) { if course.pinned == true { Image(systemName: "pin.fill").font(.caption2).foregroundStyle(.white).padding(5).background(.black.opacity(0.45), in: Circle()).padding(6).accessibilityLabel("Pinned") } }
                Rectangle().fill(look.course(course.colorHex)).frame(height: 3)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text([course.icon, course.nickname ?? course.name].compactMap { $0 }.joined(separator: " ")).font(.subheadline.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading)
                        Spacer(minLength: 2)
                        if let g = model.grade(course) { Text(model.gradesHidden ? "•••" : g.letter.isEmpty ? g.pct.map { String(format: "%.0f%%", $0) } ?? "" : g.letter).accessibilityLabel(model.gradesHidden ? "grade hidden" : g.letter.isEmpty ? g.pct.map { String(format: "%.0f%%", $0) } ?? "" : g.letter).font(.subheadline.weight(.semibold)).monospacedDigit() }
                    }
                    if isBusy { Text(next.map { [$0.title, Due.text($0, today: model.today, clock: model.clock).lowercasedFirst].filter { !$0.isEmpty }.joined(separator: ", ") } ?? "Nothing due").font(.footnote).foregroundStyle(look.quiet).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading) }
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
            }
        }
        .contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
}
private extension String { var lowercasedFirst: String { ["Today", "Tonight", "Tomorrow", "Yesterday"].contains { hasPrefix($0) } ? prefix(1).lowercased() + dropFirst() : self } }

struct CourseEditor: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    var base: Course
    @State private var c: Course
    @State private var photo: PhotosPickerItem?
    @State private var refused = false
    /// A picture was picked, perhaps the very one that is there.
    @State private var picked = false
    init(base: Course) { self.base = base; _c = State(initialValue: base) }
    var body: some View {
        NavigationStack {
            Form {
                Section { CourseArt(course: c, mayMove: true).frame(height: 110).clipShape(RoundedRectangle(cornerRadius: 8)).listRowInsets(EdgeInsets()).listRowBackground(Color.clear) }
                Section {
                    TextField(base.name, text: Binding { c.nickname ?? "" } set: { c.nickname = $0.isEmpty ? nil : $0 }).accessibilityLabel("Short name").accessibilityIdentifier("nickname")
                    TextField("Emoji", text: Binding { c.icon ?? "" } set: { c.icon = $0.isEmpty ? nil : String($0.suffix(1)) })
                    ColorPicker("Color", selection: Binding { Color(hex: c.colorHex) } set: { c.colorHex = UIColor($0).hex }, supportsOpacity: false)
                }
                Section {
                    NavigationLink("Choose a picture") { ArtPicker(chosen: isOwn ? c.cover : nil) { c.cover = $0; c.coverArt = nil; c.coverStyle = nil; picked = true } }.accessibilityIdentifier("choose-art")
                    PhotosPicker("Use a photo", selection: $photo, matching: .images)
                    Button("Use the usual picture") { c.cover = nil; c.coverArt = nil; c.coverStyle = nil; picked = false }.disabled(!isOwn)
                    if refused { Text("That picture could not be used. Try a smaller one.").font(.footnote).foregroundStyle(look.danger) }
                }
            }
            .submitLabel(.done).formScreen(look).navigationTitle("Customize").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { model.change("Saved") { d in guard let i = d.courses.firstIndex(where: { $0.id == base.id }) else { return }; d.courses[i].nickname = c.nickname; d.courses[i].icon = c.icon; d.courses[i].colorHex = c.colorHex; d.courses[i].cover = c.cover; d.courses[i].coverArt = c.coverArt; d.courses[i].coverStyle = c.coverStyle; if picked { d.choseCovers(of: [base.id]) } }; dismiss() }.disabled(!picked && c == base).accessibilityIdentifier("save") }
            }
            .onChange(of: photo) { Task { await take() } }
        }
    }
    private var isOwn: Bool { picked || model.data.hasOwnCover(c) }
    private func take() async {
        refused = false; guard let photo else { return }
        if let ref = await model.keep(photo) { c.cover = ref; c.coverArt = nil; c.coverStyle = nil; picked = true } else { refused = true }
    }
}
