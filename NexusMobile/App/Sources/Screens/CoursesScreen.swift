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
    @State private var scrolled = false
    /// As the Mac and Windows call them: large covers, small ones, or a list.
    @AppStorage("coursesShape") private var shape = "large"

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                PageHead(name: "Courses", fact: facts).padding(.horizontal, 16).padding(.top, 2)
                let isBusy = model.courses.contains { next($0) != nil }
                let least: CGFloat = type.isAccessibilitySize || shape == "list" ? 300 : shape == "small" ? model.hasSide ? 168 : 108 : model.hasSide ? 226 : 158
                LazyVGrid(columns: [GridItem(.adaptive(minimum: least), spacing: shape == "small" ? 10 : 14, alignment: .top)], spacing: shape == "large" ? 16 : 10) {
                    ForEach(model.courses) { c in
                        NavigationLink(value: c.id) { if shape == "list" { CourseLine(course: c, next: next(c)) } else { CourseCard(course: c, next: next(c), isBusy: isBusy && shape == "large", height: shape == "small" ? 66 : model.hasSide ? 124 : 104) } }.buttonStyle(.plain).accessibilityIdentifier("course-\(c.name)")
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
            .screen(look).named("Courses", showsInBar: scrolled).onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 50 } action: { _, now in scrolled = now }.workDestinations()
            .searchable(text: $query, prompt: "Find a file, link or folder")
            .toolbar { if !model.grades.isEmpty { ToolbarItem(placement: .topBarTrailing) { GradeEye().foregroundStyle(look.ink) } }; if !model.hasSide { ToolbarItem(placement: .topBarTrailing) { NavigationLink("Grades") { GPAScreen() }.foregroundStyle(look.ink).accessibilityIdentifier("open-gpa") } }
                ToolbarItem(placement: .topBarTrailing) { Menu { Picker("Show as", selection: $shape) { Label("Covers", systemImage: "square.grid.2x2").tag("large"); Label("Small", systemImage: "square.grid.3x2").tag("small"); Label("List", systemImage: "list.bullet").tag("list") } } label: { Image(systemName: shape == "list" ? "list.bullet" : "square.grid.2x2") }.foregroundStyle(look.ink).accessibilityLabel("How courses are shown").accessibilityIdentifier("courses-shape") } }
            // One course is not another: without an identity of its own, a course opened over a course kept the first one's folders (2026-12-27).
            .navigationDestination(for: UUID.self) { id in CourseScreen(id: id).onAppear { model.openCourse = id }.onDisappear { if model.openCourse == id { model.openCourse = nil } }.id(id) }
        }
        .sheet(item: $editing) { CourseEditor(base: $0) }.sheet(item: $page) { SchoolPage(link: $0) }
        .onChange(of: model.closesCourse) { query = ""; path = NavigationPath() }
        .onChange(of: model.courseToOpen, initial: true) { if let c = model.courseToOpen { query = ""; path = NavigationPath([c]); model.courseToOpen = nil } }
    }
    private func edit(_ c: Course, _ body: @escaping (inout Course) -> Void) { model.change { d in if let i = d.courses.firstIndex(where: { $0.id == c.id }) { body(&d.courses[i]) } } }
    private var facts: String { let n = model.work.filter { $0.courseID != nil && !$0.isDone && !$0.isSettled && $0.day == model.today }.count; return n == 0 ? "Nothing due today" : "\(n) due today" }
    private func next(_ c: Course) -> WorkEntry? { WorkList.groups(model.work, courseID: c.id, now: model.now, calendar: model.calendar).first { [.starred, .overdue, .today, .tomorrow, .week, .later].contains($0.kind) }?.items.first }
}

/// A course as its picture with the grade on it, its name in its own colour, and what comes next.
struct CourseCard: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    /// `isBusy`: some course has work to show, so all keep room for it.
    var course: Course, next: WorkEntry?, isBusy = true, height: CGFloat = 104
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: look.corner, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            CourseArt(course: course, mayMove: true).frame(height: height).clipped()
                .overlay(alignment: .topLeading) { if let g = model.grade(course) { GradePill(grade: g, color: course.colorHex).padding(9) } }
                .overlay(alignment: .topTrailing) { if course.pinned == true { Image(systemName: "pin.fill").font(.caption2).foregroundStyle(.white).shadow(radius: 2).padding(12).accessibilityLabel("Pinned") } }
            VStack(alignment: .leading, spacing: 3) {
                Text([course.icon, course.nickname ?? course.name].compactMap { $0 }.joined(separator: " ")).font(look.title(.headline)).fontDesign(nil).foregroundStyle(look.text(course.colorHex)).lineLimit(1)
                if isBusy {
                    Text(next?.title ?? "Nothing due").font(.subheadline).foregroundStyle(next == nil ? look.quiet : look.ink).lineLimit(1)
                    Text(next.map { Due.text($0, today: model.today, clock: model.clock) } ?? " ").font(.footnote).foregroundStyle(next?.isOverdue == true ? look.danger : look.quiet).lineLimit(1)
                }
            }
            .padding(.horizontal, 13).padding(.top, 10).padding(.bottom, 11).frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(look.panel).clipShape(shape).overlay { shape.strokeBorder(look.line, lineWidth: max(0.5, look.border)) }
        .background { if look.hardShadow > 0 { shape.fill(look.ink).offset(x: look.hardShadow, y: look.hardShadow) } }
        .shadow(color: .black.opacity(look.hardShadow > 0 ? 0 : 0.07), radius: 7, y: 3)
        .contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
}
/// A course as one line, with more room for what comes next.
struct CourseLine: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var course: Course, next: WorkEntry?
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: min(16, look.corner), style: .continuous)
        HStack(spacing: 12) {
            CourseArt(course: course).frame(width: 74, height: 50).clipShape(RoundedRectangle(cornerRadius: min(10, look.corner), style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text([course.icon, course.nickname ?? course.name].compactMap { $0 }.joined(separator: " ")).font(look.title(.headline)).fontDesign(nil).foregroundStyle(look.text(course.colorHex)).lineLimit(1)
                Text(next.map { [$0.title, Due.text($0, today: model.today, clock: model.clock)].filter { !$0.isEmpty }.joined(separator: " · ") } ?? "Nothing due").font(.subheadline).foregroundStyle(next?.isOverdue == true ? look.danger : look.quiet).lineLimit(1)
            }
            Spacer(minLength: 4); if let g = model.grade(course) { GradePill(grade: g, color: course.colorHex) }
        }
        .padding(10).background(look.panel, in: shape).overlay { shape.strokeBorder(look.line, lineWidth: max(0.5, look.border)) }.contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
}
/// A grade on a picture, light enough to read on any of them.
struct GradePill: View {
    @Environment(MobileModel.self) private var model
    var grade: CourseGrade, color: String
    var body: some View {
        let hides = model.gradesHidden, said = [grade.pct.map { $0.formatted(.number.precision(.fractionLength(0...1))) + "%" }, grade.letter.isEmpty ? nil : grade.letter].compactMap { $0 }.joined(separator: " · ")
        Text(hides ? "•••" : said).font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(Color(hex: ThemeInk.readable(color, on: ["#f4f4f6"], ratio: 5))).padding(.horizontal, 9).frame(minHeight: 24)
            .background(.white.opacity(0.9), in: Capsule()).dynamicTypeSize(...DynamicTypeSize.accessibility1).accessibilityLabel(hides ? "grade hidden" : "grade \(said)")
    }
}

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
