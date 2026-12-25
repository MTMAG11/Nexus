import SwiftUI
import PhotosUI
import NexusCore

struct CoursesScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dynamicTypeSize) private var type
    @State private var path = NavigationPath()
    @State private var editing: Course?

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: type.isAccessibilitySize ? 300 : 158), spacing: 14, alignment: .top)], spacing: 14) {
                    ForEach(model.courses) { c in
                        NavigationLink(value: c.id) { CourseCard(course: c, next: next(c)) }.buttonStyle(.plain).accessibilityIdentifier("course-\(c.name)")
                            .contextMenu {
                                Button("Customize", systemImage: "paintbrush") { editing = c }
                                Button(c.pinned == true ? "Unpin" : "Pin first", systemImage: c.pinned == true ? "pin.slash" : "pin") { withAnimation { edit(c) { $0.pinned = c.pinned == true ? nil : true } } }
                                Button("Hide", systemImage: "eye.slash") { withAnimation { _ = model.change("Hidden: \(c.nickname ?? c.name)") { d in if let i = d.courses.firstIndex(where: { $0.id == c.id }) { d.courses[i].hidden = true } } } }
                            }
                    }
                }
                .padding(16)
                let hidden = model.data.courses.filter { $0.hidden == true && !$0.archived }
                if !hidden.isEmpty { Menu("\(hidden.count) hidden") { ForEach(hidden) { c in Button("Show \(c.nickname ?? c.name)") { withAnimation { edit(c) { $0.hidden = nil } } } } }.font(.footnote).frame(minHeight: 44) }
            }
            .overlay { if model.courses.isEmpty { EmptyNote(symbol: "books.vertical", title: "No courses yet", text: "They appear once Schoology has been read, or when another of your devices shares them.") } }
            .refreshable { await model.readSchoology() }
            .screen(look).navigationTitle("Courses").navigationBarTitleDisplayMode(.inline).workDestinations()
            .toolbar { ToolbarItem(placement: .topBarTrailing) { NavigationLink("GPA") { GPAScreen() }.foregroundStyle(look.ink).accessibilityIdentifier("open-gpa") } }
            .navigationDestination(for: UUID.self) { CourseScreen(id: $0) }
        }
        .sheet(item: $editing) { CourseEditor(base: $0) }
        .onChange(of: model.courseToOpen, initial: true) { if let c = model.courseToOpen { path = NavigationPath([c]); model.courseToOpen = nil } }
    }
    private func edit(_ c: Course, _ body: @escaping (inout Course) -> Void) { model.change { d in if let i = d.courses.firstIndex(where: { $0.id == c.id }) { body(&d.courses[i]) } } }
    private func next(_ c: Course) -> WorkEntry? { WorkList.groups(model.work, courseID: c.id, now: model.now, calendar: model.calendar).first { [.starred, .overdue, .today, .tomorrow, .week, .later].contains($0.kind) }?.items.first }
}

private struct CourseCard: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var course: Course, next: WorkEntry?
    var body: some View {
        Panel(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                CourseArt(course: course).frame(height: 74).clipped().overlay(alignment: .topTrailing) { if course.pinned == true { Image(systemName: "pin.fill").font(.caption2).foregroundStyle(.white).padding(5).background(.black.opacity(0.45), in: Circle()).padding(6).accessibilityLabel("Pinned") } }
                Rectangle().fill(look.course(course.colorHex)).frame(height: 3)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text([course.icon, course.nickname ?? course.name].compactMap { $0 }.joined(separator: " ")).font(.subheadline.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading)
                        Spacer(minLength: 2)
                        if let g = model.grade(course) { Text(g.letter.isEmpty ? g.pct.map { String(format: "%.0f%%", $0) } ?? "" : g.letter).font(.subheadline.weight(.semibold)).monospacedDigit() }
                    }
                    Text(next.map { "\($0.title), \(Due.text($0, today: model.today, clock: model.clock).lowercasedFirst)" } ?? "Nothing due").font(.footnote).foregroundStyle(look.quiet).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading)
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
            }
        }
        .contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
}
private extension String { var lowercasedFirst: String { ["Today", "Tonight", "Tomorrow", "Yesterday"].contains { hasPrefix($0) } ? prefix(1).lowercased() + dropFirst() : self } }

struct CourseScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var editing = false
    @State private var page: SchoolLink?
    @State private var showsDone = false
    var id: UUID

    var body: some View {
        if let c = model.course(id) {
            let groups = WorkList.groups(model.work, courseID: id, now: model.now, calendar: model.calendar), done = WorkList.groups(model.work, filter: .done, courseID: id, now: model.now, calendar: model.calendar).first?.items ?? []
            let open = groups.filter { ![.settled, .past].contains($0.kind) }.flatMap(\.items), past = groups.filter { [.settled, .past].contains($0.kind) }.flatMap(\.items) + done
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 0) {
                        CourseArt(course: c, mayMove: true).frame(height: 132).clipped()
                        Rectangle().fill(look.course(c.colorHex)).frame(height: 4)
                    }
                    VStack(alignment: .leading, spacing: 20) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text([c.icon, c.nickname ?? c.name].compactMap { $0 }.joined(separator: " ")).font(.title2.weight(look.heading)).accessibilityAddTraits(.isHeader)
                            if let n = nextClass { Text(n).font(.subheadline).foregroundStyle(look.quiet) }
                        }
                        .padding(.horizontal, 4)
                        if let g = model.grade(c) { GradePanel(grade: g, color: c.colorHex) }
                        if open.isEmpty { Panel { Text("Nothing due in this course.").foregroundStyle(look.quiet) } } else { WorkPanel(title: "To do", entries: open, showsCourse: false) }
                        if !past.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Button { withAnimation(.snappy) { showsDone.toggle() } } label: { HStack { SectionTitle(text: "Finished and past", count: past.count); Image(systemName: "chevron.down").rotationEffect(.degrees(showsDone ? 180 : 0)).font(.caption.weight(.semibold)).foregroundStyle(look.quiet) }.padding(.horizontal, 4).frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain)
                                if showsDone { Panel(padding: 0) { VStack(spacing: 0) { ForEach(past) { WorkRow(entry: $0, showsCourse: false) } } } }
                            }
                        }
                        Materials(courseID: id)
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.bottom, 20)
            }
            .screen(look).navigationTitle("").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Menu {
                Button("Customize", systemImage: "paintbrush") { editing = true }
                if let u = link(c) { Button("Open in Schoology", systemImage: "arrow.up.right") { page = SchoolLink(url: u, title: c.name) } }
            } label: { Image(systemName: "ellipsis.circle") }.accessibilityLabel("Course options").accessibilityIdentifier("course-options") } }
            .sheet(isPresented: $editing) { CourseEditor(base: c) }
            .sheet(item: $page) { SchoolPage(link: $0) }
        }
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
    private func link(_ c: Course) -> URL? { guard let host = model.data.syncLink?.account.host, let n = c.schoologyIDs?.first else { return nil }; return URL(string: "https://\(host)/course/\(n)/materials") }
}

/// The official grade first, with where it came from; then what has been recorded, drawn as steps because that is what it is.
private struct GradePanel: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dynamicTypeSize) private var type
    var grade: CourseGrade, color: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Grade").padding(.horizontal, 4)
            Panel {
                VStack(alignment: .leading, spacing: 10) {
                    let row = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
                    row {
                        Text(grade.letter.isEmpty ? shown(grade.pct) : grade.letter).font(.system(.largeTitle, design: look.design).weight(.light)).accessibilityIdentifier("grade")
                        if !grade.letter.isEmpty, grade.pct != nil { Text(shown(grade.pct)).monospacedDigit().foregroundStyle(look.quiet).accessibilityLabel("\(shown(grade.pct).dropLast()) percent") }
                        if !type.isAccessibilitySize { Spacer() }; Text(grade.period).font(.footnote).foregroundStyle(look.quiet)
                    }
                    if grade.series.count > 1 { Steps(series: grade.series, color: look.course(color)).frame(height: 44).accessibilityLabel("Recorded grade, \(shown(grade.series.first?.last)) to \(shown(grade.series.last?.last))") }
                    ForEach(Array(grade.changes.suffix(3).reversed().enumerated()), id: \.offset) { _, c in
                        HStack(alignment: .firstTextBaseline) { Text(c.n).lineLimit(1); Spacer(); Text(c.from.isEmpty ? c.to : "\(c.from) → \(c.to)").monospacedDigit().foregroundStyle(look.quiet) }.font(.subheadline).accessibilityElement(children: .combine)
                    }
                    Text((grade.src == "schoology" ? "From Schoology" : "Entered by you") + (grade.readingDate.map { ", read " + $0.formatted(.relative(presentation: .named)) } ?? "")).font(.footnote).foregroundStyle(look.quiet)
                }
            }
        }
    }
    private func shown(_ p: Double?) -> String { p.map { $0.formatted(.number.precision(.fractionLength(0...2))) + "%" } ?? "" }
    private struct Steps: View {
        var series: [[Double]], color: Color
        var body: some View {
            Canvas { ctx, size in
                let v = series.map { $0[1] }, t = series.map { $0[0] }, lo = v.min()! - 1, hi = v.max()! + 1, from = t.first!, to = max(t.last!, from + 1)
                var p = Path()
                for i in v.indices {
                    let x = (t[i] - from) / (to - from) * (size.width - 6), y = (1 - (v[i] - lo) / (hi - lo)) * (size.height - 6) + 3
                    if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: p.currentPoint!.y)); p.addLine(to: CGPoint(x: x, y: y)) }
                }
                ctx.stroke(p, with: .color(color), lineWidth: 2)
                if let e = p.currentPoint { ctx.fill(Path(ellipseIn: CGRect(x: e.x - 3, y: e.y - 3, width: 6, height: 6)), with: .color(color)) }
            }
        }
    }
}

/// The course's folders as Schoology arranges them, holding the work and files that have been read.
private struct Materials: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.openURL) private var openURL
    @State private var open: Set<String> = []
    @State private var page: SchoolLink?
    var courseID: UUID
    var body: some View {
        let all = model.data.assignments.filter { $0.courseID == courseID && $0.deletedAt == nil && $0.school?.folder?.isEmpty == false }
        let folders = Dictionary(grouping: all) { $0.school!.folder!.joined(separator: " › ") }
        if !folders.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Materials", count: folders.count).padding(.horizontal, 4)
                Panel(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(folders.keys.sorted(), id: \.self) { f in
                            Button { withAnimation(.snappy) { if !open.insert(f).inserted { open.remove(f) } } } label: {
                                HStack(spacing: 12) { Image(systemName: "folder").foregroundStyle(look.quiet).frame(width: 22); Text(f).lineLimit(2).multilineTextAlignment(.leading); Spacer(); Image(systemName: "chevron.down").rotationEffect(.degrees(open.contains(f) ? 180 : 0)).font(.caption.weight(.semibold)).foregroundStyle(look.quiet) }.padding(.horizontal, 14).frame(minHeight: 48).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).accessibilityIdentifier("folder-\(f)")
                            if open.contains(f) {
                                ForEach(folders[f]!) { a in
                                    NavigationLink(value: WorkEntry.Ref.assignment(a.id)) { HStack(spacing: 12) { Image(systemName: a.isAssessment ? "checklist" : "doc.text").foregroundStyle(look.quiet).frame(width: 22); Text(a.title).lineLimit(2); Spacer() }.padding(.leading, 30).padding(.trailing, 14).frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain)
                                    ForEach(a.resources, id: \.self) { r in ResourceRow(link: r) { if let u = URL(string: r.url) { if SchoolSession.isSchool(u) { page = SchoolLink(url: u, title: r.title) } else { openURL(u) } } }.padding(.leading, 44) }
                                }
                            }
                        }
                    }
                }
            }
            .sheet(item: $page) { SchoolPage(link: $0) }
        }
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
                    PhotosPicker("Choose a photo", selection: $photo, matching: .images)
                    Button("Use the usual picture") { c.cover = nil; c.coverArt = nil }.disabled(c.cover == nil)
                    if refused { Text("That picture could not be used. Try a smaller one.").font(.footnote).foregroundStyle(look.danger) }
                }
                ForEach(Scenes.groups, id: \.0) { group in
                    Section(group.0) {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                            ForEach(group.1, id: \.0) { id, name in
                                let chosen = c.cover == "lib:px-\(id)"
                                Button { c.cover = "lib:px-\(id)"; c.coverArt = nil } label: { CourseArt(course: { var x = c; x.cover = "lib:px-\(id)"; x.coverArt = nil; return x }()).frame(height: 44).clipShape(RoundedRectangle(cornerRadius: 6)).overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(chosen ? look.accent : .clear, lineWidth: 3) } }
                                    .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel(name).accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier("scene-\(id)")
                            }
                        }
                    }
                }
            }
            .submitLabel(.done).formScreen(look).navigationTitle("Customize").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { model.change("Saved") { d in guard let i = d.courses.firstIndex(where: { $0.id == base.id }) else { return }; d.courses[i].nickname = c.nickname; d.courses[i].icon = c.icon; d.courses[i].colorHex = c.colorHex; d.courses[i].cover = c.cover; d.courses[i].coverArt = c.coverArt }; dismiss() }.disabled(c == base).accessibilityIdentifier("save") }
            }
            .onChange(of: photo) { Task { await take() } }
        }
    }
    private func take() async {
        refused = false
        guard let photo, let raw = try? await photo.loadTransferable(type: Data.self), let image = UIImage(data: raw) else { return }
        let scale = min(1, 1200 / max(image.size.width, image.size.height)), size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        guard let jpeg = UIGraphicsImageRenderer(size: size, format: format).image(actions: { _ in image.draw(in: CGRect(origin: .zero, size: size)) }).jpegData(compressionQuality: 0.8) else { refused = true; return }
        let url = "data:image/jpeg;base64," + jpeg.base64EncodedString(), result = AssetStore.store(url)
        if result == .stored || result == .already { c.cover = "asset:" + AssetStore.id(of: url); c.coverArt = nil } else { refused = true }
    }
}
