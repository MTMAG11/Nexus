import SwiftUI
import NexusCore
import NexusArt

// A course as Schoology has it: materials and folders, work, grades, updates and people, read from the school's pages and kept for when one is offline.
// What changes something at the school (handing in, tests, posting) opens the school's own page.

/// The course's sections. The ones Nexus has no screen for open Schoology's page.
struct CourseTabs: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var course: Course
    var body: some View {
        let s = model.school, _ = s.version, menu = course.sections.first.flatMap { s.pages.shelf?.read(PageShelf.materials($0, nil), MaterialPage.self)?.page.sections } ?? [], own = [("materials", "Materials"), ("work", "Assignments"), ("grades", "Grades"), ("updates", "Updates"), ("members", "People")]
        HStack(spacing: 2) {
            ForEach(own, id: \.0) { key, title in
                let on = s.tab == key
                Button { s.path = []; s.tab = key } label: {
                    Text(title).font(desk.font(13, on ? .semibold : .regular)).foregroundStyle(on ? desk.text : desk.muted).padding(.horizontal, 12).frame(height: 32)
                        .overlay(alignment: .bottom) { Rectangle().fill(on ? desk.accent : .clear).frame(height: 2).padding(.horizontal, 10) }.contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("tab-\(key)")
            }
            let rest = menu.filter { !["materials", "student_grades", "profile", "updates", "members"].contains($0.key) }
            if !rest.isEmpty { Menu("More") { ForEach(rest) { r in Button(r.title) { s.open(r.url, r.title, itself: true) } } }.menuStyle(.borderlessButton).fixedSize().padding(.leading, 8) }
            Spacer(minLength: 8)
            if s.isReading { ProgressView().controlSize(.small) }
            else if let p = s.problem { Button(p == .signedOut || p == .otherAccount ? "Sign In Again" : "Try Again") { if p == .signedOut || p == .otherAccount { s.isSigningIn = true } else { Task { await s.read() } } }.help("\(p.title). \(p.text)") }
            if let u = s.address(course, "materials") { Button { s.open(u, model.courseLabel(course), itself: true) } label: { Image(systemName: "arrow.up.right.square") }.buttonStyle(.plain).foregroundStyle(desk.muted).help("Open in Schoology") }
        }
        .overlay(alignment: .bottom) { Rectangle().fill(desk.border.opacity(0.6)).frame(height: 1) }
    }
}

struct CourseWorkspace: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @State private var front = PageOnScreen<MaterialPage>()
    @State private var width: CGFloat = 0
    var course: Course
    var edit: () -> Void
    var body: some View {
        let s = model.school, number = course.sections.first ?? ""
        VStack(spacing: 0) {
            if !s.path.isEmpty { trail.padding(.horizontal, 28).padding(.top, 16).padding(.bottom, 10) }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch s.path.last {
                    case .folder(let f): CourseBanner(course: course, title: f.path.last ?? "Materials"); split("folder") { FolderPane(place: f).id(f) }
                    case .work(let id): WorkPane(id: id, wide: width >= 760).id(id)
                    case .talk(let d): VStack(alignment: .leading, spacing: 16) { DiscussionPane(place: d, course: course).id(d) }.frame(maxWidth: 900, alignment: .leading)
                    case nil:
                        CourseHeader(course: course, showsPanel: s.tab == "grades", edit: edit)
                        CourseTabs(course: course)
                        if number.isEmpty { Text("This course isn't on Schoology.").foregroundStyle(desk.muted).padding(.vertical, 20) }
                        else { split(s.tab) {
                            switch s.tab {
                            case "grades": GradesPane(course: course, number: number)
                            case "updates": UpdatesPane(name: "updates-\(number)", url: "https://\(s.host)/course/\(number)/feed?page=0", page: s.address(course, "updates"), saysPlace: false)
                            case "members": MembersPane(number: number, url: s.address(course, "members"))
                            default: MaterialsPane(place: FolderPlace(course: course.id, school: number, folder: nil, path: [], color: nil), live: front)
                            }
                        } }
                    }
                }
                .padding(.horizontal, 28).padding(.top, s.path.isEmpty ? 18 : 4).padding(.bottom, 32).frame(maxWidth: .infinity, alignment: .leading)
            }
            .id("\(course.id) \(s.path.count) \(s.tab)")
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        }
        .task(id: "\(number) \(s.version) \(s.isIn)") { if !number.isEmpty { await front.show(PageShelf.materials(number, nil), "materials", s.address(course, "materials"), s.pages) { $0.found } } }
    }
    /// What was chosen, and beside it, where there is room, what it does not say.
    private func split<V: View>(_ shown: String, @ViewBuilder _ main: () -> V) -> some View {
        let side = CourseBeside(course: course, shown: shown)
        return HStack(alignment: .top, spacing: 32) {
            VStack(alignment: .leading, spacing: 16, content: main).frame(maxWidth: .infinity, alignment: .topLeading)
            if width >= 760, !side.isEmpty(model) { side.frame(width: min(320, width * 0.34)) }
        }
    }
    /// The way back, and every folder on it.
    private var trail: some View {
        let s = model.school
        return HStack(spacing: 6) {
            Button { s.path.removeLast() } label: { Image(systemName: "chevron.left").frame(width: 26, height: 24).contentShape(Rectangle()) }.keyboardShortcut("[").help("Back").accessibilityLabel("Back")
            Button(model.courseLabel(course)) { s.path = [] }
            ForEach(Array(s.path.enumerated()), id: \.offset) { n, step in
                Image(systemName: "chevron.right").imageScale(.small).foregroundStyle(desk.muted)
                Button(name(step)) { s.path = Array(s.path.prefix(n + 1)) }.disabled(n == s.path.count - 1)
            }
            Spacer(minLength: 0)
        }
        .buttonStyle(.plain).font(desk.font(13)).lineLimit(1)
    }
    private func name(_ s: SchoolDesk.Step) -> String {
        switch s { case .folder(let f): f.path.last ?? "Folder"; case .work(let id): model.data.assignments.first { $0.id == id }?.title ?? "Assignment"; case .talk(let d): d.title.isEmpty ? "Discussion" : d.title }
    }
}

// MARK: Pieces

/// Where a page stands when it is not simply up to date.
struct PageLine: View {
    @Environment(\.desk) private var desk
    var problem: SchoolProblem?
    var at: Date?
    var isLoading: Bool
    var isEmpty: Bool
    var body: some View {
        if isLoading, isEmpty { ProgressView().controlSize(.small).frame(maxWidth: .infinity).padding(.vertical, 24) }
        else if let problem { Label([problem.title, at.map { "from " + $0.formatted(.relative(presentation: .named)) }].compactMap { $0 }.joined(separator: " · "), systemImage: "exclamationmark.circle").font(desk.font(12)).foregroundStyle(desk.muted) }
    }
}
/// A group of rows on the theme's surface.
struct Rows<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View { VStack(alignment: .leading, spacing: 0) { content }.deskSurface(padding: 6).frame(maxWidth: .infinity, alignment: .leading) }
}
/// A file, a link or a page, and where it leads.
struct FileRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var title: String, url: String
    var itself = false
    var body: some View {
        let host = URL(string: url)?.host ?? "", ours = SchoolSession.isSchool(URL(string: url))
        HStack(spacing: 10) {
            Image(systemName: ours ? "doc" : "link").foregroundStyle(desk.muted).frame(width: 18)
            Text(title.isEmpty ? host : title).lineLimit(2)
            Spacer(minLength: 8)
            if !ours { Text(host).font(desk.font(12)).foregroundStyle(desk.muted).lineLimit(1) }
        }
        .hoverRow().rowAction { model.school.open(url, title, itself: itself) }
    }
}
struct FileRows: View {
    var files: [MaterialItem.PageFile], pictures = 0, page: String?
    @Environment(AppModel.self) private var model
    var body: some View {
        if !files.isEmpty || pictures > 0 { Rows {
            ForEach(files, id: \.self) { FileRow(title: $0.title, url: $0.url) }
            if pictures > 0, let page { FileRow(title: pictures == 1 ? "1 picture on Schoology" : "\(pictures) pictures on Schoology", url: page, itself: true) }
        } }
    }
}
/// What people wrote, each under what it answers.
struct TalkRows: View {
    @Environment(\.desk) private var desk
    var items: [Talk], page: String?
    var body: some View {
        LazyVStack(alignment: .leading, spacing: 8) { ForEach(items) { t in
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 6) { Text(t.who).font(desk.font(13, .semibold)); if t.admin == true { Text("Teacher").font(desk.font(11)).foregroundStyle(desk.accent) }; Spacer(minLength: 6); Text(t.when ?? "").font(desk.font(12)).foregroundStyle(desk.muted) }
                if !t.text.isEmpty { Text(LinkedText.make(t.text)).font(desk.font(14)).textSelection(.enabled) }
                ForEach(t.files ?? [], id: \.self) { FileRow(title: $0.title, url: $0.url) }
                if let n = t.pictures, n > 0, let page { FileRow(title: n == 1 ? "1 picture on Schoology" : "\(n) pictures on Schoology", url: page, itself: true) }
            }
            .deskSurface(padding: 14).padding(.leading, CGFloat(min(4, t.depth ?? 0)) * 22)
        } }
    }
}

// MARK: Materials

struct FolderPane: View {
    @Environment(AppModel.self) private var model
    @State private var live = PageOnScreen<MaterialPage>()
    var place: FolderPlace
    var body: some View {
        MaterialsPane(place: place, live: live).task(id: "\(model.school.version)") { if let f = place.folder { await live.show(PageShelf.materials(place.school, f), "materials", "https://\(model.school.host)/course/\(place.school)/materials?f=\(f)", model.school.pages) { $0.found } } }
    }
}
struct MaterialsPane: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @State private var finding: String?
    var place: FolderPlace, live: PageOnScreen<MaterialPage>
    var body: some View {
        let items = live.page?.items ?? []
        PageLine(problem: live.problem, at: live.at, isLoading: live.isLoading, isEmpty: items.isEmpty)
        if !items.isEmpty || (live.page?.unread ?? 0) > 0 { Rows {
            ForEach(items) { i in row(i); ForEach(i.kind == "folder" ? [] : i.files ?? [], id: \.self) { FileRow(title: $0.title, url: $0.url).padding(.leading, 28) } }
            if let n = live.page?.unread, n > 0 { FileRow(title: "\(n) more on Schoology", url: "https://\(model.school.host)/course/\(place.school)/materials" + (place.folder.map { "?f=\($0)" } ?? ""), itself: true) }
        } }
        else if live.page != nil, !live.isLoading { Text("Nothing here yet.").foregroundStyle(desk.muted).frame(maxWidth: .infinity).padding(.vertical, 20) }
        else if live.page == nil, !live.isLoading, live.problem == nil { Text("This hasn't been read yet.").foregroundStyle(desk.muted).frame(maxWidth: .infinity).padding(.vertical, 20) }
    }
    private func row(_ i: MaterialItem) -> some View {
        let work = i.work.flatMap { w in model.data.assignments.first { $0.schoologyID == w && $0.deletedAt == nil } } ?? (i.kind == "discussion" ? URL(string: i.url).flatMap { SchoolAddress.work(at: $0, in: model.data) } : nil)
        let under = work.flatMap { w in w.dueDate.map { Format.due($0, hasTime: w.hasTime) } } ?? [i.note, i.about?.replacingOccurrences(of: "\n", with: " ")].compactMap { $0 }.first { !$0.isEmpty }
        return HStack(spacing: 10) {
            Image(systemName: work?.isCompleted == true || i.done == true ? "checkmark.circle" : Self.symbol(i.kind)).foregroundStyle(i.kind == "folder" ? Color(hex: Self.colors[i.color ?? ""] ?? "#8a8f98") : desk.muted).frame(width: 20)
            VStack(alignment: .leading, spacing: 1) { Text(i.title).lineLimit(2); if let under { Text(under).font(desk.font(12)).foregroundStyle(desk.muted).lineLimit(1) } }
            Spacer(minLength: 8)
            if let g = work?.school?.score, !model.gradesHidden { Text(g).font(desk.font(13)).monospacedDigit().foregroundStyle(desk.muted) }
            if finding == i.id { ProgressView().controlSize(.mini) } else if i.locked == true { Image(systemName: "lock").foregroundStyle(desk.muted).accessibilityLabel("Locked") }
            else { Image(systemName: i.kind == "link" ? "arrow.up.right" : "chevron.right").imageScale(.small).foregroundStyle(desk.muted) }
        }
        .hoverRow().rowAction { go(i, work) }.accessibilityIdentifier("material-\(i.title)")
    }
    private func go(_ i: MaterialItem, _ work: Assignment?) {
        let s = model.school
        if i.kind == "folder" { s.path.append(.folder(FolderPlace(course: place.course, school: place.school, folder: i.folder, path: place.path + [i.title], color: i.color))) }
        else if let work { s.path.append(.work(work.id)) }
        else if i.kind == "discussion" { s.path.append(.talk(DiscussionPlace(url: i.url, title: i.title, course: place.course))) }
        else if finding == nil { finding = i.id; Task { let u = await s.pages.address(of: i); finding = nil; if let u { s.open(u.absoluteString, i.title) } } }
    }
    static func symbol(_ kind: String) -> String {
        switch kind { case "folder": "folder.fill"; case "assignment": "doc.text"; case "assessment": "checklist"; case "discussion": "bubble.left.and.bubble.right"; case "link": "link"; case "page": "doc.richtext"; case "album": "photo.on.rectangle"; case "package": "shippingbox"; case "tool": "puzzlepiece.extension"; case "file": "paperclip"; default: "doc" }
    }
    static let colors = ["red": "#e5646e", "orange": "#ec9040", "yellow": "#e8bf3f", "green": "#6bbf59", "blue": "#5b8def", "purple": "#a678de", "pink": "#e77fb3", "black": "#6b7280", "gray": "#8a8f98", "grey": "#8a8f98", "brown": "#a1785a", "turquoise": "#3fb8af"]
}

// MARK: An assignment

struct WorkPane: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @State private var live = PageOnScreen<WorkPage>()
    @State private var handed = PageOnScreen<SubmissionPage>()
    var id: UUID, wide = true
    var body: some View {
        if let a = model.data.assignments.first(where: { $0.id == id && $0.deletedAt == nil }) {
            let s = model.school, talk = a.url?.contains("/discussion/") == true, due = a.dueDate.map { "Due " + Format.due($0, hasTime: a.hasTime) } ?? "No due date"
            if let c = model.course(a.courseID) { CourseBanner(course: c, title: a.title, under: due) } else { VStack(alignment: .leading, spacing: 4) { Text(a.title).font(desk.font(24, .semibold, heading: true)).textSelection(.enabled); Text(due).foregroundStyle(desk.muted) } }
            if wide {
                HStack(alignment: .top, spacing: 32) {
                    VStack(alignment: .leading, spacing: 16) { top(a); text(a); talks(a, talk) }.frame(maxWidth: .infinity, alignment: .topLeading)
                    VStack(alignment: .leading, spacing: 16) { belongings(a); notes(a) }.frame(width: 330)
                }
            } else { top(a); text(a); belongings(a); notes(a); talks(a, talk) }
            Color.clear.frame(height: 0).task(id: "\(id) \(s.pages.mayReadGrades) \(s.isIn)") {
                guard let n = a.schoologyID, let u = a.url, SchoolSession.isSchool(URL(string: u)), !talk else { return }
                await live.show("work-\(n)", "assignment", u, s.pages, preview: a.details) { $0.found }
                if let last = live.page?.newest { await handed.show("handed-\(n)", "submission", last, s.pages) { $0.found } }
            }
        } else { DeskEmpty(icon: "questionmark", title: "This is no longer here", detail: "It was removed here or on another device.") }
    }
    @ViewBuilder private func top(_ a: Assignment) -> some View {
        let s = model.school, late = a.isOverdue(now: model.now, calendar: model.schoolCalendar), i = a.school
        HStack(spacing: 8) {
            Button { model.toggleAssignment(a.id) } label: { Label(a.isCompleted ? "Done" : "Mark Done", systemImage: a.isCompleted ? "checkmark.circle.fill" : "checkmark") }.buttonStyle(MainPill()).help("Your own mark. It doesn't hand anything in.")
            if let u = live.page?.submit, !u.isEmpty { Button(live.page?.mine.isEmpty == true ? "Hand In" : "Hand In Again") { s.open(u, a.title, itself: true) }.accessibilityIdentifier("hand-in") }
            if let u = a.url { Button("Open in Schoology") { s.open(u, a.title, itself: true) } }
            Button("Edit…") { model.editor = .assignment(a, isNew: false) }
        }
        let facts = [late ? ("Overdue", true) : nil, i?.score.map { ("Score " + (model.gradesHidden ? "•••" : $0), false) }, i?.handInWords.map { ($0, false) }, i?.folder.flatMap { $0.isEmpty ? nil : ($0.joined(separator: " › "), false) }].compactMap { $0 }
        if !facts.isEmpty { Flow { ForEach(Array(facts.enumerated()), id: \.offset) { _, f in Text(f.0).font(desk.font(12, .medium)).monospacedDigit().foregroundStyle(f.1 ? desk.danger : desk.text).padding(.horizontal, 11).padding(.vertical, 4).background(desk.surface2, in: Capsule()) } } }
        if !model.gradesHidden, let c = comment(a) { Text(c).font(desk.font(14)).textSelection(.enabled).padding(.leading, 12).overlay(alignment: .leading) { Rectangle().fill(model.course(a.courseID).map { Color(hex: $0.colorHex) } ?? desk.accent).frame(width: 2) }.frame(maxWidth: .infinity, alignment: .leading).deskSurface(padding: 16).accessibilityLabel("Teacher's comment: \(c)") }
    }
    @ViewBuilder private func text(_ a: Assignment) -> some View {
        let p = live.page
        // Schoology's lists show only the beginning of a long text; the page has the rest.
        let whole = p?.text ?? "", words = (a.details.hasSuffix("…") || a.details.hasSuffix("...") || a.details.isEmpty) && whole.count >= a.details.count ? whole : a.details
        if !words.isEmpty { Text(LinkedText.make(words)).font(desk.font(14)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).deskSurface(padding: 16) }
        PageLine(problem: live.problem, at: live.at, isLoading: live.isLoading, isEmpty: p == nil)
    }
    @ViewBuilder private func belongings(_ a: Assignment) -> some View {
        let p = live.page, s = model.school
        let known = ResourceLink.tidy(a.resources), files = known.map { MaterialItem.PageFile(title: $0.title, url: $0.url) } + (p?.links ?? []).filter { l in !known.contains { $0.url == l.url } }
        if !files.isEmpty || (p?.pictures ?? 0) > 0 { SectionTitle("Attachments", count: files.count); FileRows(files: files, pictures: p?.pictures ?? 0, page: a.url) }
        if let p, !p.mine.isEmpty { SectionTitle("Handed in", count: p.mine.count); Rows { ForEach(p.mine, id: \.self) { FileRow(title: $0.title, url: $0.url, itself: true) } } }
        if s.pages.mayReadGrades, !model.gradesHidden, let h = handed.page, !h.items.isEmpty { SectionTitle("Feedback"); TalkRows(items: h.items, page: p?.newest) }
    }
    @ViewBuilder private func notes(_ a: Assignment) -> some View {
        if !a.notes.isEmpty { SectionTitle("My notes"); Text(a.notes).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).deskSurface(padding: 16) }
    }
    @ViewBuilder private func talks(_ a: Assignment, _ talk: Bool) -> some View {
        let p = live.page
        if let r = p?.criteria, !r.isEmpty { SectionTitle("Rubric"); RubricRows(rows: r, page: a.url) }
        if let t = p?.talk, !t.isEmpty { SectionTitle("Comments", count: t.count); TalkRows(items: t, page: a.url) }
        if talk, let u = a.url { DiscussionPane(place: DiscussionPlace(url: u, title: a.title), isPart: true) }
    }
    private func comment(_ a: Assignment) -> String? {
        guard model.school.pages.mayReadGrades, let n = a.schoologyID, !n.isEmpty, let c = model.course(a.courseID)?.sections.first, let r = model.school.pages.shelf?.read(PageShelf.grades(c), GradePage.self)?.page.course else { return nil }
        return r.periods.flatMap { $0.items + $0.categories.flatMap(\.items) }.first { $0.assignmentId == n }?.comment.flatMap { $0.isEmpty ? nil : $0 }
    }
}
/// The levels a rubric has. The page does not say which one was given, so neither does this.
struct RubricRows: View {
    @Environment(\.desk) private var desk
    var rows: [WorkPage.Criterion], page: String?
    var body: some View {
        Rows {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                DisclosureGroup(r.title) { VStack(alignment: .leading, spacing: 6) {
                    if !r.about.isEmpty { Text(r.about).foregroundStyle(desk.muted) }
                    ForEach(Array(r.levels.enumerated()), id: \.offset) { _, l in HStack(alignment: .firstTextBaseline, spacing: 12) { Text(l.title).fontWeight(.semibold).monospacedDigit().frame(minWidth: 44, alignment: .leading); Text(l.about).frame(maxWidth: .infinity, alignment: .leading) } }
                }.padding(.vertical, 6).padding(.leading, 18) }.hoverRow()
            }
            if let page { FileRow(title: "See your marks on Schoology", url: page, itself: true) }
        }
    }
}

// MARK: Discussions, updates, people

struct DiscussionPane: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @State private var live = PageOnScreen<DiscussionPage>()
    var place: DiscussionPlace, isPart = false, course: Course? = nil
    var body: some View {
        let p = live.page
        if !isPart, let course { CourseBanner(course: course, title: p.flatMap { $0.title.isEmpty ? nil : $0.title } ?? place.title) }
        PageLine(problem: live.problem, at: live.at, isLoading: live.isLoading, isEmpty: p == nil)
        if let p {
            if !p.text.isEmpty { VStack(alignment: .leading, spacing: 8) { Text(LinkedText.make(p.text)).font(desk.font(14)).textSelection(.enabled); if !p.who.isEmpty { Text(p.who).font(desk.font(12)).foregroundStyle(desk.muted) } }.frame(maxWidth: .infinity, alignment: .leading).deskSurface(padding: 16) }
            FileRows(files: p.links + p.files, pictures: p.pictures, page: place.url)
            HStack { SectionTitle("Posts", count: p.posts.count); Button(p.canPost ? "Post or Reply" : "Open on Schoology") { model.school.open(place.url, place.title, itself: true) } }
            if p.posts.isEmpty { Text(p.hidden ? "Posts appear once you've posted yours." : "Nobody has posted yet.").foregroundStyle(desk.muted) }
            TalkRows(items: p.posts, page: place.url)
        } else if live.problem != nil { Button("Open on Schoology") { model.school.open(place.url, place.title, itself: true) } }
        Color.clear.frame(height: 0).task(id: "\(place.url) \(model.school.isIn)") { await live.show("talk-" + (URL(string: place.url)?.path.split(separator: "/").last.map(String.init) ?? ""), "discussion", place.url, model.school.pages) { $0.found } }
    }
}
struct UpdatesPane: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @State private var live = PageOnScreen<FeedPage>()
    @State private var adding = false
    var name: String, url: String, page: String?, saysPlace: Bool
    var body: some View {
        let items = live.page?.items ?? []
        PageLine(problem: live.problem, at: live.at, isLoading: live.isLoading, isEmpty: items.isEmpty)
        ForEach(items) { PostRow(post: $0, page: page, saysPlace: saysPlace) }
        if let more = live.page?.more, !more.isEmpty, !items.isEmpty { Button("Earlier updates") { Task { await older(more) } }.disabled(adding).frame(maxWidth: .infinity) }
        if live.page != nil, items.isEmpty, live.page?.unread == 0, !live.isLoading { Text("No updates.").foregroundStyle(desk.muted).frame(maxWidth: .infinity).padding(.vertical, 20) }
        if let n = live.page?.unread, n > 0, let page { Button("\(n) more on Schoology") { model.school.open(page, "Updates", itself: true) }.buttonStyle(.link) }
        Color.clear.frame(height: 0).task(id: "\(name) \(model.school.isIn)") { await live.show(name, "feed", url, model.school.pages) { $0.found || $0.unread == 0 } }
    }
    private func older(_ u: String) async {
        adding = true; defer { adding = false }
        if let more = try? await model.school.pages.ask("feed", u, FeedPage.self) { live.add { p in let had = Set(p.items.map(\.id)), new = more.items.filter { !had.contains($0.id) }; p.items += new; p.more = new.isEmpty ? nil : more.more; p.unread += more.unread } }
    }
}
struct PostRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @State private var all: WholePost?
    @State private var talks = false
    @State private var asking = false
    var post: FeedPage.Post, page: String?, saysPlace: Bool
    var body: some View {
        let there = post.url.flatMap { $0.isEmpty ? nil : $0 } ?? page, links = post.files ?? [], late = (all?.links ?? []).filter { l in !links.contains { $0.url == l.url } }, said = post.talk ?? []
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) { Text(post.who).font(desk.font(13, .semibold)); if saysPlace, let p = post.place { Text(ClassName.short(p)).font(desk.font(12)).foregroundStyle(desk.muted).lineLimit(1) }; Spacer(); Text(post.at.map { Format.stamp(Date(timeIntervalSince1970: $0)) } ?? post.when ?? "").font(desk.font(12)).foregroundStyle(desk.muted) }
            Text(LinkedText.make(all?.text ?? post.text)).font(desk.font(14)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            if all == nil, let w = post.whole, !w.isEmpty { Button("Read all") { Task { asking = true; defer { asking = false }; if let t = try? await model.school.pages.ask("whole", w, WholePost.self), t.found, t.text.count >= post.text.count - 4 { all = t } else if let there { model.school.open(there, "Updates", itself: true) } } }.buttonStyle(.link).disabled(asking) }
            ForEach(links + late, id: \.self) { FileRow(title: $0.title, url: $0.url) }
            HStack(spacing: 14) {
                if let n = post.pictures, n > 0, let page { Button(n == 1 ? "1 picture" : "\(n) pictures") { model.school.open(page, "Updates", itself: true) } }
                if post.poll == true, let there { Button("Open the poll") { model.school.open(there, "Updates", itself: true) } }
                if let n = post.comments, n > 0 { Button(n == 1 ? "1 comment" : "\(n) comments") { if said.isEmpty { if let there { model.school.open(there, "Updates", itself: true) } } else { talks.toggle() } } }
            }.buttonStyle(.link)
            if talks { TalkRows(items: said, page: there); if let there { Button("Reply on Schoology") { model.school.open(there, "Updates", itself: true) }.buttonStyle(.link) } }
        }
        .deskSurface(padding: 16)
    }
}
struct MembersPane: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @State private var live = PageOnScreen<MemberPage>()
    @State private var adding = false
    var number: String, url: String?
    var body: some View {
        let all = live.page?.items ?? []
        PageLine(problem: live.problem, at: live.at, isLoading: live.isLoading, isEmpty: all.isEmpty)
        group("Teachers", all.filter { $0.admin == true }); group("Students", all.filter { $0.admin != true })
        if let more = live.page?.more, !more.isEmpty { Button("More members") { Task { adding = true; defer { adding = false }; if let m = try? await model.school.pages.ask("members", more, MemberPage.self) { live.add { p in let had = Set(p.items.map(\.id)); p.items += m.items.filter { !had.contains($0.id) }; p.more = m.more } } } }.disabled(adding).frame(maxWidth: .infinity) }
        Color.clear.frame(height: 0).task(id: "\(number) \(model.school.isIn)") { await live.show("members-\(number)", "members", url, model.school.pages) { $0.found } }
    }
    @ViewBuilder private func group(_ title: String, _ people: [MemberPage.Person]) -> some View {
        if !people.isEmpty { SectionTitle(title, count: people.count); Rows { ForEach(people) { p in HStack {
            Text(p.name); Spacer()
            if let u = p.url { Button("Profile") { model.school.open(u, p.name, itself: true) } }
            if let m = p.message { Button { model.school.open(m, "Message", itself: true) } label: { Image(systemName: "envelope") }.help("Message \(p.name) on Schoology").accessibilityLabel("Message \(p.name)") }
        }.buttonStyle(.borderless).hoverRow() } } }
    }
}

// MARK: Grades

struct GradesPane: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @State private var live = PageOnScreen<GradePage>()
    @State private var period: String?
    @State private var trying = false
    @State private var entries: [String: WhatIf.Entry] = [:]
    var course: Course, number: String
    var body: some View {
        let s = model.school, report = live.page?.course
        Group {
            if !s.readsGrades { HStack { Text("Nexus isn't reading your grades on this Mac.").foregroundStyle(desk.muted); Button("Read My Grades") { s.setGrades(true) } }.padding(.vertical, 12) }
            else if model.gradesHidden { HStack { Text("Grades are hidden").foregroundStyle(desk.muted); GradeEye() }.padding(.vertical, 12) }
            else {
                PageLine(problem: live.problem, at: live.at, isLoading: live.isLoading, isEmpty: report == nil)
                if let report {
                    let shown = report.periods.filter { !$0.categories.isEmpty || !$0.items.isEmpty }, now = shown.first { $0.id == period } ?? shown.last
                    HStack(spacing: 12) {
                        if shown.count > 1 { Picker("Grading period", selection: Binding { now?.id ?? "" } set: { period = $0 }) { ForEach(shown) { Text($0.name).tag($0.id) } }.labelsHidden().fixedSize() }
                        else if let now { Text(now.name).foregroundStyle(desk.muted) }
                        if let g = now?.grade, !g.isEmpty { Text(g.text).monospacedDigit().fontWeight(.semibold) }
                        Spacer()
                        if trying, let w = WhatIf.work(report, entries), let p = w.percent, !entries.isEmpty { Text("Would be \([w.letter, percent(p)].compactMap { $0 }.joined(separator: "  "))" + (w.before.map { ", from \(percent($0))" } ?? "")).monospacedDigit().foregroundStyle(desk.accent).accessibilityIdentifier("would-be") }
                        if now != nil { Button(trying ? "Stop Trying" : "What If") { trying.toggle(); entries = [:] } }
                    }
                    if let now {
                        ForEach(now.categories) { c in group(c.name, c.weight, c.grade, c.items) }
                        if !now.items.isEmpty { group(now.categories.isEmpty ? "Graded work" : "Other", nil, nil, now.items) }
                    } else { Text("No graded work yet.").foregroundStyle(desk.muted).padding(.vertical, 16) }
                    if let n = live.page?.left, n > 0, let u = s.address(course, "student_grades") { Button("\(n) more rows on Schoology") { s.open(u, "Grades", itself: true) }.buttonStyle(.link) }
                }
            }
        }
        Color.clear.frame(height: 0).task(id: "\(number) \(s.version) \(s.readsGrades) \(s.isIn)") { if s.readsGrades { await live.show(PageShelf.grades(number), "grades", s.address(course, "student_grades"), s.pages) { $0.found } } else { live.clear() } }
    }
    private func percent(_ p: Double) -> String { p.formatted(.number.precision(.fractionLength(0...2))) + "%" }
    @ViewBuilder private func group(_ name: String, _ weight: Double?, _ mark: CourseReport.Mark?, _ items: [CourseReport.Item]) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) { Text(name).font(desk.font(13, .semibold)); if let weight { Text(percent(weight)).font(desk.font(12)).foregroundStyle(desk.muted).help("What it counts for") }; Spacer(); if let mark, !mark.isEmpty { Text(mark.text).monospacedDigit() } }.padding(.horizontal, 8)
        if !items.isEmpty { Rows { ForEach(items) { row($0) } } }
    }
    private func row(_ i: CourseReport.Item) -> some View {
        let known = model.data.assignments.first { $0.schoologyID == i.assignmentId && $0.schoologyID?.isEmpty == false && $0.deletedAt == nil }
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                VStack(alignment: .leading, spacing: 1) { Text(i.title).lineLimit(2); if let d = i.due, !d.isEmpty { Text(d).font(desk.font(12)).foregroundStyle(desk.muted) } }
                Spacer(minLength: 8)
                if trying, i.max != nil { TryField(item: i, entry: entries[i.entry]) { entries[i.entry] = $0 } }
                else { Text(score(i)).monospacedDigit().foregroundStyle(i.missing == true ? desk.danger : i.graded == true ? desk.text : desk.muted) }
            }
            if let c = i.comment, !c.isEmpty { Text(c).font(desk.font(13)).foregroundStyle(desk.muted).textSelection(.enabled).accessibilityLabel("Teacher's comment: \(c)") }
        }
        .hoverRow().rowAction(i.title) { if trying { return }; if let known { model.school.path.append(.work(known.id)) } else if let u = i.assignmentId.flatMap({ $0.isEmpty ? nil : "https://\(model.school.host)/assignment/\($0)" }) ?? model.school.address(course, "student_grades") { model.school.open(u, i.title) } }
    }
    private func number(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(0...2))) }
    private func score(_ i: CourseReport.Item) -> String {
        if let s = i.score { return i.max.map { "\(number(s)) / \(number($0))" } ?? number(s) }
        if let e = i.exception, !e.isEmpty { return e }
        if i.missing == true { return "Missing" }; if i.exempt == true { return "Excused" }
        let m = [i.letter ?? "", i.percentShown ?? ""].filter { !$0.isEmpty }.joined(separator: "  "); if !m.isEmpty { return m }
        if i.pending == true { return "Being graded" }
        return i.max.map { "– / " + number($0) } ?? (i.handedIn == true ? "Handed in" : "–")
    }
    private struct TryField: View {
        var item: CourseReport.Item, entry: WhatIf.Entry?, set: (WhatIf.Entry?) -> Void
        @State private var text = ""
        var body: some View {
            HStack(spacing: 4) {
                TextField("Score", text: $text, prompt: Text(item.score.map { $0.formatted(.number.grouping(.never).precision(.fractionLength(0...2))) } ?? "–")).textFieldStyle(.roundedBorder).multilineTextAlignment(.trailing).frame(width: 64)
                    .onChange(of: text) { let t = text.trimmingCharacters(in: .whitespaces); set(t.isEmpty ? nil : (try? FloatingPointFormatStyle<Double>.number.parseStrategy.parse(t)).flatMap { $0.isFinite && $0 >= 0 ? WhatIf.Entry(score: $0, max: item.max) : nil }) }
                Text("/ " + (item.max ?? 0).formatted(.number.precision(.fractionLength(0...2)))).monospacedDigit().foregroundStyle(.secondary)
            }
        }
    }
}
