import SwiftUI
import NexusCore

struct CourseScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dynamicTypeSize) private var type
    @State private var editing = false
    @State private var arranging = false
    @State private var page: SchoolLink?
    @State private var shown = "materials"
    @State private var isPast = false
    /// How much lies above the page: the clock and the buttons.
    @State private var above: CGFloat = 0
    /// iOS draws the bar solid then, and would hide the upper half of the picture (found on a phone, 2026-12-28).
    @Environment(\.accessibilityReduceTransparency) private var solid
    @State private var front = PageOnScreen<MaterialPage>()
    @State private var width: CGFloat = 0
    var id: UUID

    var body: some View {
        if let c = model.course(id) {
            let all = sections(c), kept = model.data.preferences.courseSections ?? CourseSections(), known = Dictionary(all.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
            let pinned = kept.pinned.compactMap { known[$0] }, more = kept.sorted(all.dropFirst(2).map(\.key)).compactMap { known[$0] }.filter { !kept.isPinned($0.key) }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
                    header(c)
                    Section {
                        let wide = width >= 760, beside = wide ? CourseBeside(course: c, shown: shown) : nil
                        HStack(alignment: .top, spacing: 28) {
                            VStack(alignment: .leading, spacing: 16) {
                                switch shown {
                                case "grades": CourseGrades(course: c, open: visit)
                                case "work": CourseWork(courseID: id)
                                case "updates": CourseUpdates(school: schoolID(c), url: known["updates"]?.url, open: visit)
                                case "members": CourseMembers(school: schoolID(c), url: known["members"]?.url, open: visit)
                                default: CourseMaterials(place: FolderPlace(course: id, school: schoolID(c), folder: nil, path: [], color: nil), live: front, showsDue: !wide, open: visit) { withAnimation(.snappy) { shown = "work" } }
                                }
                            }.frame(maxWidth: .infinity, alignment: .leading)
                            // What the chosen section does not say stands beside it, where there is room.
                            if let beside, !beside.isEmpty(model) { beside.frame(width: 320) }
                        }
                        .padding(.horizontal, wide ? 28 : 16).padding(.top, 14).padding(.bottom, 24)
                    } header: { bar(Array(all.prefix(2)) + pinned, more) }
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentInsets.top } action: { _, now in above = solid ? 0 : now }
            .toolbarBackgroundVisibility(isPast ? .automatic : .hidden, for: .navigationBar)
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 112 } action: { _, now in withAnimation(.easeOut(duration: 0.15)) { isPast = now } }
            .screen(look).navigationTitle(c.nickname ?? c.name).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) { Text(isPast ? c.nickname ?? c.name : "").font(.headline).lineLimit(1).accessibilityHidden(true) }
                ToolbarItem(placement: .topBarTrailing) { Menu {
                    Button("Customize", systemImage: "paintbrush") { editing = true }
                    Button("Arrange Sections", systemImage: "arrow.up.arrow.down") { arranging = true }.accessibilityIdentifier("arrange")
                    if let u = address(c, "materials") { Button("Open in Schoology", systemImage: "arrow.up.right") { visit(u, c.name) } }
                    // The same class under last semester's number.
                    ForEach(Array(c.sections.dropFirst()), id: \.self) { s in if let host = model.data.syncLink?.account.host, let u = URL(string: "https://\(host)/course/\(s)/materials") { Button("Earlier Section", systemImage: "clock.arrow.circlepath") { visit(u, c.name) } } }
                } label: { Image(systemName: "ellipsis.circle") }.accessibilityLabel("Course options").accessibilityIdentifier("course-options") }
            }
            .onChange(of: model.gradesToOpen, initial: true) { if model.gradesToOpen == id { shown = "grades"; model.gradesToOpen = nil } }
            .sheet(isPresented: $editing) { CourseEditor(base: c) }
            .sheet(isPresented: $arranging) { ArrangeSections(all: Array(all.dropFirst(2))) }
            .sheet(item: $page) { SchoolPage(link: $0) }
            .refreshable { if shown == "materials" { await load(c, force: true) } }
            .task(id: "\(model.pagesVersion) \(model.book.currentID?.uuidString ?? "")") { await load(c, force: false) }
        }
    }
    private func load(_ c: Course, force: Bool) async { let s = schoolID(c); guard !s.isEmpty else { return }; await front.show(PageShelf.materials(s, nil), "materials", address(c, "materials")?.absoluteString, model.pages, force: force) { $0.found } }

    // MARK: What there is
    private func schoolID(_ c: Course) -> String { c.sections.first ?? "" }
    private func address(_ c: Course, _ part: String) -> URL? { guard let host = model.data.syncLink?.account.host, !schoolID(c).isEmpty else { return nil }; return URL(string: "https://\(host)/course/\(schoolID(c))/\(part)") }
    private func sections(_ c: Course) -> [CourseSection] {
        let menu = front.page?.sections ?? []
        var out = [CourseSection(key: "materials", title: "Materials", symbol: "folder", url: nil), CourseSection(key: "grades", title: "Grades", symbol: "chart.bar", url: nil), CourseSection(key: "work", title: "Assignments", symbol: "checklist", url: nil)]
        for s in menu where !["materials", "student_grades", "profile"].contains(s.key) { out.append(CourseSection(key: s.key, title: s.key == "members" ? "People" : s.title, symbol: CourseSection.symbol(s.key, tool: s.tool == true), url: s.url, count: s.count)) }
        return out
    }
    private func choose(_ s: CourseSection) {
        if s.isNative { withAnimation(.snappy(duration: 0.2)) { shown = s.key } } else if let u = s.url.flatMap(URL.init(string:)) { visit(u, s.title) }
    }
    private func visit(_ u: URL, _ title: String) { if model.opensHere(u) { page = model.schoolLink(u, title: title) } else { UIApplication.shared.open(u) } }

    // MARK: The top
    private func header(_ c: Course) -> some View {
        let open = model.work.filter { $0.courseID == id && !$0.isDone && !$0.isSettled }.count
        return CoverHead(course: c, title: [c.icon, c.nickname ?? c.name].compactMap { $0 }.joined(separator: " "), under: [nextClass, open == 0 ? nil : "\(open) open"].compactMap { $0 }.joined(separator: " · "), above: above, height: 128, moves: true) {
            if shown != "grades", !model.gradesHidden, let g = model.grade(c) {
                Button { withAnimation(.snappy(duration: 0.2)) { shown = "grades" } } label: {
                    Text(g.pct.map { $0.formatted(.number.precision(.fractionLength(0...1))) + "%" } ?? g.letter).font(.headline).monospacedDigit().foregroundStyle(.black).padding(.horizontal, 13).frame(minHeight: 34).background(.white.opacity(0.93), in: Capsule()).frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Grade " + (g.pct.map { $0.formatted(.number.precision(.fractionLength(0...1))) + " percent" } ?? g.letter)).accessibilityHint("Shows grades")
            }
        }
    }
    private func bar(_ first: [CourseSection], _ more: [CourseSection]) -> some View {
        let visitor = more.first { $0.key == shown }
        return HStack(spacing: 0) { ScrollViewReader { r in
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    ForEach(first + [visitor].compactMap { $0 }) { s in
                        let on = s.key == shown
                        Button { choose(s) } label: {
                            HStack(spacing: 5) { Text(s.title).font(.subheadline.weight(on ? .semibold : .regular)); if let n = s.count, n > 0 { Text("\(n)").font(.caption2.weight(.semibold)).monospacedDigit().padding(.horizontal, 5).padding(.vertical, 1).background(look.accent, in: Capsule()).foregroundStyle(look.onAccent) } }
                                .foregroundStyle(on ? look.ink : look.quiet).padding(.horizontal, 12).frame(minHeight: 44)
                                .overlay(alignment: .bottom) { Rectangle().fill(on ? look.accent : .clear).frame(height: 2).padding(.horizontal, 12) }.contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).id(s.key).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("section-\(s.key)")
                        .contextMenu { if !["materials", "grades"].contains(s.key) { pinButton(s) } }
                    }
                    if type.isAccessibilitySize { rest(more) }
                }
                .padding(.horizontal, 8)
            }
            .scrollIndicators(.hidden).onChange(of: shown) { _, k in Task { try? await Task.sleep(for: .milliseconds(80)); withAnimation { r.scrollTo(k, anchor: .center) } } }        // a section that joins the bar has no place in it yet
        }
            // Always in reach, however much is pinned. At the largest text sizes it would leave the others no room.
            if !type.isAccessibilitySize { rest(more).padding(.trailing, 8) }
        }
        .background(look.ground).overlay(alignment: .bottom) { Rectangle().fill(look.line).frame(height: 0.5) }
    }
    @ViewBuilder private func rest(_ more: [CourseSection]) -> some View {
        if !more.isEmpty {
            Menu {
                ForEach(more) { s in Button { choose(s) } label: { Label(s.count.map { "\(s.title) (\($0))" } ?? s.title, systemImage: s.symbol) } }
                Divider(); Button("Arrange…", systemImage: "pin") { arranging = true }
            } label: { HStack(spacing: 4) { Text("More"); Image(systemName: "chevron.down").font(.caption2.weight(.semibold)) }.font(.subheadline).foregroundStyle(look.quiet).padding(.horizontal, 12).frame(minHeight: 44).contentShape(Rectangle()) }
                .menuStyle(.button).buttonStyle(SmallButton()).menuOrder(.fixed).accessibilityIdentifier("section-more")
        }
    }
    private func pinButton(_ s: CourseSection) -> some View {
        let on = model.data.preferences.courseSections?.isPinned(s.key) == true
        return Button(on ? "Unpin" : "Pin", systemImage: on ? "pin.slash" : "pin") { model.change { var k = $0.preferences.courseSections ?? CourseSections(); k.pin(s.key, !on); $0.preferences.courseSections = k } }
    }
    private var nextClass: String? {
        for n in 0..<14 {
            let day = model.today.adding(days: n)
            if let b = TimetableEngine.day(day, in: model.data.timetables, zone: model.schoolZone).blocks.first(where: { $0.schoolClass?.courseID == id && $0.end > model.now }) {
                let when = b.start <= model.now ? "Now, until \(model.clock.time(b.end))" : (n == 0 ? "Today" : n == 1 ? "Tomorrow" : model.clock.text(day, .dateTime.weekday(.wide))) + " at " + model.clock.time(b.start)
                return [when, b.room.isEmpty ? nil : b.room].compactMap { $0 }.joined(separator: " · ")
            }
        }
        return nil
    }
}

/// How a page that belongs to a course begins: its picture, with the page's name on it, and a line in the course's color. It reaches up behind the clock and the buttons.
struct CoverHead<End: View>: View {
    @Environment(\.look) private var look
    /// iOS draws the bar solid then, and would hide the upper half of the picture (found on a phone, 2026-12-28).
    @Environment(\.accessibilityReduceTransparency) private var solid
    var course: Course, over: String? = nil, title: String, under = "", above: CGFloat, height: CGFloat, moves = false
    @ViewBuilder var end: End
    var body: some View {
        let up = solid ? 0 : above
        VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    if let over { Text(over).font(.subheadline.weight(.medium)) }
                    Text(title).font(look.title(.title1)).fontDesign(nil).lineLimit(3).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    if !under.isEmpty { Text(under).font(.subheadline).lineLimit(2) }
                }.foregroundStyle(.white).shadow(color: .black.opacity(0.35), radius: 5, y: 1)
                Spacer(minLength: 0)
                end
            }
            .padding(.horizontal, 20).padding(.top, 24 + up).padding(.bottom, 12).frame(maxWidth: .infinity, minHeight: height + up, alignment: .bottomLeading)
            .background {
                CourseArt(course: course, mayMove: moves).overlay { LinearGradient(stops: [.init(color: .black.opacity(0.28), location: 0), .init(color: .black.opacity(0.12), location: 0.35), .init(color: .black.opacity(0.74), location: 1)], startPoint: .top, endPoint: .bottom) }.clipped().allowsHitTesting(false)
            }
            Rectangle().fill(look.course(course.colorHex)).frame(height: 3)
        }.padding(.top, -up)
    }
}
/// The bar over a cover: clear while the picture is under it, with the page's name once it has gone.
struct OverCover: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Binding var above: CGFloat
    @State private var isPast = false
    var name: String, height: CGFloat, on: Bool
    func body(content: Content) -> some View {
        content.onScrollGeometryChange(for: CGFloat.self) { $0.contentInsets.top } action: { _, now in above = solid || !on ? 0 : now }
            .toolbarBackgroundVisibility(isPast || !on ? .automatic : .hidden, for: .navigationBar)
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > height - 16 } action: { _, now in withAnimation(.easeOut(duration: 0.15)) { isPast = now } }
            .navigationTitle(name).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .principal) { Text(isPast ? name : "").font(.headline).lineLimit(1).accessibilityHidden(true) } }
    }
}
/// What is still to do in the course and how its grade moved, beside whatever is read of it.
struct CourseBeside: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var course: Course, shown: String
    private func open(_ m: MobileModel) -> [WorkEntry] { shown == "work" ? [] : WorkList.groups(m.work, courseID: course.id, now: m.now, calendar: m.calendar).filter { ![.settled, .past, .undated, .done].contains($0.kind) }.flatMap(\.items) }
    private func moved(_ m: MobileModel) -> [CourseGrade.Change] { shown == "grades" || m.gradesHidden ? [] : Array((m.grade(course)?.changes ?? []).sorted { $0.at > $1.at }.prefix(4)) }
    func isEmpty(_ m: MobileModel) -> Bool { open(m).isEmpty && moved(m).isEmpty }
    var body: some View {
        let work = open(model), marks = moved(model)
        VStack(alignment: .leading, spacing: 22) {
            if !work.isEmpty { WorkPanel(title: "To do", entries: Array(work.prefix(4)), showsCourse: false) }
            if !marks.isEmpty { VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Grade changes").padding(.horizontal, 4)
                Panel(padding: 0) { VStack(spacing: 0) { ForEach(Array(marks.enumerated()), id: \.offset) { _, g in
                    HStack(alignment: .firstTextBaseline, spacing: 10) { Text(g.n).lineLimit(2); Spacer(minLength: 6); Text(g.from.isEmpty ? g.to : "\(g.from) → \(g.to)").font(.subheadline.weight(.semibold)).monospacedDigit() }.padding(.horizontal, 14).padding(.vertical, 9).frame(minHeight: 46).accessibilityElement(children: .combine)
                } } }
            } }
        }
    }
}

/// Which sections stand beside Materials and Grades, and the order of all of them. The same for every course.
private struct ArrangeSections: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    @State private var keys: [String] = []
    var all: [CourseSection]
    var body: some View {
        let known = Dictionary(all.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a }), kept = model.data.preferences.courseSections ?? CourseSections()
        NavigationStack {
            List {
                ForEach(keys, id: \.self) { k in if let s = known[k] {
                    HStack(spacing: 12) {
                        Button { change { $0.pin(k, !kept.isPinned(k)); $0.arrange(keys) } } label: { Image(systemName: kept.isPinned(k) ? "pin.fill" : "pin").foregroundStyle(kept.isPinned(k) ? look.accent : look.quiet).frame(width: 36, height: 44) }.buttonStyle(.plain).accessibilityLabel(kept.isPinned(k) ? "Unpin \(s.title)" : "Pin \(s.title)").accessibilityIdentifier("pin-\(k)")
                        Label(s.title, systemImage: s.symbol)
                    }
                } }
                .onMove { keys.move(fromOffsets: $0, toOffset: $1); change { $0.arrange(keys) } }
                .listRowBackground(look.panel)
            }
            .environment(\.editMode, .constant(.active)).screen(look).navigationTitle("Sections").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large]).onAppear { let s = kept.sorted(all.map(\.key)); keys = kept.pinned.filter(s.contains) + s.filter { !kept.isPinned($0) } }
    }
    private func change(_ body: @escaping (inout CourseSections) -> Void) { model.change { var k = $0.preferences.courseSections ?? CourseSections(); body(&k); $0.preferences.courseSections = k } }
}

/// Everything due and done in the course.
private struct CourseWork: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var courseID: UUID
    var body: some View {
        let groups = WorkList.groups(model.work + model.filed, courseID: courseID, now: model.now, calendar: model.calendar), done = WorkList.groups(model.work, filter: .done, courseID: courseID, now: model.now, calendar: model.calendar).first?.items ?? []
        let open = groups.filter { ![.settled, .past].contains($0.kind) }.flatMap(\.items), past = groups.filter { [.settled, .past].contains($0.kind) }.flatMap(\.items) + done
        if !open.isEmpty { WorkPanel(title: "To do", entries: open, showsCourse: false) }
        if !past.isEmpty { WorkPanel(title: "Finished and past", entries: past, showsCourse: false) }
        if open.isEmpty, past.isEmpty { Text("No assignments yet.").foregroundStyle(look.quiet).padding(.vertical, 20).frame(maxWidth: .infinity) }
    }
}

/// Where a page stands when it is not simply up to date.
struct PageState: View {
    @Environment(\.look) private var look
    var problem: SchoolProblem?
    var at: Date?
    var isLoading: Bool
    var isEmpty: Bool
    var body: some View {
        if isLoading, isEmpty { ProgressView().frame(maxWidth: .infinity).padding(.vertical, 28) }
        else if let problem { HStack(spacing: 6) { Image(systemName: "exclamationmark.circle"); Text([problem.title, at.map { "from " + $0.formatted(.relative(presentation: .named)) }].compactMap { $0 }.joined(separator: " · ")) }.font(.footnote).foregroundStyle(look.quiet).padding(.horizontal, 4).accessibilityElement(children: .combine).accessibilityIdentifier("page-state") }
    }
}

// MARK: Materials

struct FolderScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var live = PageOnScreen<MaterialPage>()
    @State private var page: SchoolLink?
    @State private var above: CGFloat = 0
    @State private var width: CGFloat = 0
    var place: FolderPlace
    var body: some View {
        let c = model.course(place.course), title = place.path.last ?? "Materials"
        ScrollView { VStack(alignment: .leading, spacing: 0) {
            if let c { CoverHead(course: c, over: ([c.nickname ?? c.name] + place.path.dropLast()).joined(separator: " › "), title: title, above: above, height: 92) {} }
            HStack(alignment: .top, spacing: 28) {
                VStack(alignment: .leading, spacing: 16) { CourseMaterials(place: place, live: live, open: visit) {} }.frame(maxWidth: .infinity, alignment: .leading)
                if width >= 760, let c { let side = CourseBeside(course: c, shown: "folder"); if !side.isEmpty(model) { side.frame(width: 320) } }
            }.padding(.horizontal, width >= 760 ? 28 : 16).padding(.vertical, 16)
        } }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .screen(look).modifier(OverCover(above: $above, name: title, height: 92, on: c != nil))
            .sheet(item: $page) { SchoolPage(link: $0) }
            .refreshable { await load(true) }.task(id: model.pagesVersion) { await load(false) }
    }
    private func load(_ force: Bool) async { guard let f = place.folder, let host = model.data.syncLink?.account.host else { return }; await live.show(PageShelf.materials(place.school, f), "materials", "https://\(host)/course/\(place.school)/materials?f=\(f)", model.pages, force: force) { $0.found } }
    private func visit(_ u: URL, _ title: String) { if model.opensHere(u) { page = model.schoolLink(u, title: title) } else { UIApplication.shared.open(u) } }
}

/// One level of the course's folders, in the school's own order.
struct CourseMaterials: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var place: FolderPlace, live: PageOnScreen<MaterialPage>, showsDue = true, open: (URL, String) -> Void, seeWork: () -> Void
    @State private var finding: String?
    var body: some View {
        let page = live.page ?? fromWork, due = showsDue && place.path.isEmpty ? WorkList.groups(model.work, courseID: place.course, now: model.now, calendar: model.calendar).filter { ![.settled, .past, .undated].contains($0.kind) }.flatMap(\.items) : []
        if !due.isEmpty {
            Panel(padding: 0) { VStack(spacing: 0) {
                ForEach(due.prefix(3)) { WorkRow(entry: $0, showsCourse: false) }
                if due.count > 3 { Button("All \(due.count) assignments", action: seeWork).font(.subheadline).foregroundStyle(look.accent).frame(maxWidth: .infinity, minHeight: 44) }
            } }
        }
        PageState(problem: live.problem, at: live.at, isLoading: live.isLoading, isEmpty: page.items.isEmpty)
        if !page.items.isEmpty || page.unread > 0 {
            Panel(padding: 0) { VStack(spacing: 0) {
                ForEach(page.items) { i in row(i); if i.id != page.items.last?.id || page.unread > 0 { Rectangle().fill(look.line).frame(height: 0.5).padding(.leading, 50) } }
                if page.unread > 0, let u = address { Button { open(u, place.path.last ?? "Materials") } label: { HStack(spacing: 12) { Image(systemName: "questionmark.square.dashed").foregroundStyle(look.quiet).frame(width: 24); Text("\(page.unread) more on Schoology"); Spacer(); Image(systemName: "arrow.up.right").font(.footnote).foregroundStyle(look.quiet) }.padding(.horizontal, 14).frame(minHeight: 48).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityIdentifier("unread") }
            } }
        } else if !live.isLoading, live.problem == nil { Text("Nothing here yet.").foregroundStyle(look.quiet).frame(maxWidth: .infinity).padding(.vertical, 20) }
    }
    private var address: URL? { model.data.syncLink.flatMap { URL(string: "https://\($0.account.host)/course/\(place.school)/materials" + (place.folder.map { "?f=\($0)" } ?? "")) } }

    @ViewBuilder private func row(_ i: MaterialItem) -> some View {
        let work = i.work.flatMap { w in model.data.assignments.first { $0.schoologyID == w && $0.deletedAt == nil } } ?? (i.kind == "discussion" ? URL(string: i.url).flatMap(model.work(at:)) : nil), entry = work.flatMap { model.entry(.assignment($0.id)) }
        if i.kind == "folder" {
            NavigationLink(value: FolderPlace(course: place.course, school: place.school, folder: i.folder, path: place.path + [i.title], color: i.color)) { label(i, nil) }.buttonStyle(.plain).accessibilityIdentifier("folder-\(i.title)")
        } else if let work {
            NavigationLink(value: WorkEntry.Ref.assignment(work.id)) { label(i, entry) }.buttonStyle(.plain).accessibilityIdentifier("material-\(i.title)")
        } else if i.kind == "discussion" {
            NavigationLink(value: DiscussionPlace(url: i.url, title: i.title, course: place.course)) { label(i, nil) }.buttonStyle(.plain).accessibilityIdentifier("material-\(i.title)")
        } else {
            Button { go(i) } label: { label(i, nil) }.buttonStyle(.plain).accessibilityIdentifier("material-\(i.title)")
            ForEach(i.files ?? [], id: \.self) { f in ResourceRow(link: ResourceLink(title: f.title, url: f.url)) { if let u = URL(string: f.url) { open(u, f.title) } }.padding(.leading, 36) }
        }
    }
    private func label(_ i: MaterialItem, _ e: WorkEntry?) -> some View {
        let under = e.map { $0.day == nil ? "" : Due.text($0, today: model.today, clock: model.clock) }.flatMap { $0.isEmpty ? nil : $0 } ?? [i.note, i.about?.replacingOccurrences(of: "\n", with: " ")].compactMap { $0 }.first { !$0.isEmpty }
        return HStack(spacing: 12) {
            Image(systemName: symbol(i, e)).foregroundStyle(i.kind == "folder" ? look.course(Self.colors[i.color ?? ""] ?? "#8a8f98") : e?.isDone == true ? look.positive : look.quiet).frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(i.title).lineLimit(3).multilineTextAlignment(.leading)
                if let under { Text(under).font(.footnote).foregroundStyle(e?.isOverdue == true ? look.danger : look.quiet).lineLimit(1) }
            }
            Spacer(minLength: 4)
            if model.isBookmarked(i, place) { Image(systemName: "bookmark.fill").font(.caption).foregroundStyle(look.accent).accessibilityLabel("Bookmarked") }
            if let s = work(e), !model.gradesHidden { Text(s).font(.subheadline).monospacedDigit().foregroundStyle(look.quiet) }
            if finding == i.id { ProgressView() } else if i.locked == true { Image(systemName: "lock").font(.footnote).foregroundStyle(look.quiet).accessibilityLabel("Locked") }
            else { Image(systemName: i.kind == "link" ? "arrow.up.right" : "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(look.quiet).accessibilityHidden(true) }
        }
        .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 50).contentShape(Rectangle()).accessibilityElement(children: .combine)
        .accessibilityLabel([i.title, i.kind == "other" ? nil : i.kind, under].compactMap { $0 }.joined(separator: ", "))
        .contextMenu { if !i.url.isEmpty || i.folder != nil { Button(model.isBookmarked(i, place) ? "Remove Bookmark" : "Bookmark", systemImage: model.isBookmarked(i, place) ? "bookmark.slash" : "bookmark") { model.toggleBookmark(i, place) } } }
    }
    private func work(_ e: WorkEntry?) -> String? { guard let e, case .assignment(let id) = e.id else { return nil }; return model.data.assignments.first { $0.id == id }?.school?.score }
    private func symbol(_ i: MaterialItem, _ e: WorkEntry?) -> String { e?.isDone == true || i.done == true ? "checkmark.circle" : Self.symbol(i) }
    static func symbol(_ i: MaterialItem) -> String {
        switch i.kind { case "folder": return "folder.fill"; case "assignment": return "doc.text"; case "assessment": return "checklist"; case "discussion": return "bubble.left.and.bubble.right"; case "link": return "link"; case "page": return "doc.richtext"
        case "album": return "photo.on.rectangle"; case "package": return "shippingbox"; case "tool": return "puzzlepiece.extension"; case "file": return "paperclip"; default: return "doc" }
    }
    static let colors = ["red": "#e5646e", "orange": "#ec9040", "yellow": "#e8bf3f", "green": "#6bbf59", "blue": "#5b8def", "purple": "#a678de", "pink": "#e77fb3", "black": "#6b7280", "gray": "#8a8f98", "grey": "#8a8f98", "brown": "#a1785a", "turquoise": "#3fb8af"]
    /// A link kept in the materials leads to its place at once; everything else to its page.
    private func go(_ i: MaterialItem) {
        guard finding == nil else { return }; finding = i.id      // the others stay readable meanwhile
        Task { let u = await model.pages.address(of: i); finding = nil; if let u { open(u, i.title) } }
    }
    /// What the work itself says of its folders, until the pages have been read here: another device's reading, or the calendar link.
    private var fromWork: MaterialPage {
        var folders: [String] = [], out = MaterialPage(found: true)
        for a in model.data.assignments where a.courseID == place.course && a.deletedAt == nil {
            let f = a.school?.folder ?? []; guard f.starts(with: place.path), !f.isEmpty else { continue }
            if f.count > place.path.count { if !folders.contains(f[place.path.count]) { folders.append(f[place.path.count]) } }
            else { out.items.append(MaterialItem(id: a.id.uuidString, kind: a.isAssessment ? "assessment" : "assignment", title: a.title, url: a.url ?? "", work: a.schoologyID)) }
        }
        out.items = folders.map { MaterialItem(id: "f" + $0, kind: "folder", title: $0, url: "") } + out.items; return out
    }
}
