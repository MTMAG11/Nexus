import SwiftUI
import NexusCore

// The other native sections of a course: grades, updates, members.

/// The grade, how it is made up, what the teacher wrote, and what it would be.
struct CourseGrades: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dynamicTypeSize) private var type
    @State private var live = PageOnScreen<GradePage>()
    @State private var period: String?
    @State private var trying = false
    @State private var entries: [String: WhatIf.Entry] = [:]
    @State private var editing: CourseReport.Item?
    @State private var allChanges = false
    var course: Course, open: (URL, String) -> Void
    private var school: String { course.sections.first ?? "" }
    private var host: String { model.data.syncLink?.account.host ?? "" }

    var body: some View {
        let refused = model.book.current?.kind == .school && model.book.current?.readsGrades == false
        let g = model.grade(course), report = live.page?.course
        if refused, g == nil {
            VStack(spacing: 10) { Text("Grades are not read on this phone.").foregroundStyle(look.quiet); Button("Read my grades") { model.setGrades(true); Task { await load(true) } }.buttonStyle(.bordered) }.frame(maxWidth: .infinity).padding(.vertical, 20)
        } else if model.gradesHidden { GradesCovered() } else {
            VStack(alignment: .leading, spacing: 16) {
                if g != nil || report?.grade.isEmpty == false { top(g, report) }
                PageState(problem: live.problem, at: live.at, isLoading: live.isLoading, isEmpty: report == nil)
                if let report {
                    let shown = report.periods.filter { !$0.categories.isEmpty || !$0.items.isEmpty }, now = shown.first { $0.id == period } ?? shown.first { $0.name == g?.period } ?? shown.last
                    if shown.count > 1 { Picker("Grading period", selection: Binding { now?.id ?? "" } set: { period = $0 }) { ForEach(shown) { Text($0.name).tag($0.id) } }.pickerStyle(.menu).tint(look.accent).padding(.leading, -8).accessibilityIdentifier("period") }
                    if let now {
                        ForEach(now.categories) { c in group(c.name, c.weight, c.grade, c.items) }
                        if !now.items.isEmpty { group(now.categories.isEmpty ? "Graded work" : "Other", nil, nil, now.items) }
                    } else { Text("No graded work yet.").foregroundStyle(look.quiet).frame(maxWidth: .infinity).padding(.vertical, 20) }
                    if let left = live.page?.left, left > 0, let u = address { Button("\(left) more rows on Schoology") { open(u, "Grades") }.font(.subheadline).tint(look.accent) }
                }
                if let g, !g.changes.isEmpty { changes(g) }
            }
            .task(id: "\(model.pagesVersion) \(school)") { await load(false) }
            .sheet(item: $editing) { i in ScoreEditor(item: i, entry: entries[i.entry]) { entries[i.entry] = $0 } }
        }
    }
    private var address: URL? { URL(string: "https://\(host)/course/\(school)/student_grades") }
    private func load(_ force: Bool) async {
        guard !school.isEmpty, model.book.current?.readsGrades != false else { live.clear(); return }
        await live.show(PageShelf.grades(school), "grades", host.isEmpty ? nil : address?.absoluteString, model.pages, force: force) { $0.found }
    }
    private func shown(_ p: Double?) -> String { p.map { $0.formatted(.number.precision(.fractionLength(0...2))) + "%" } ?? "" }

    @ViewBuilder private func top(_ g: CourseGrade?, _ report: CourseReport?) -> some View {
        let letter = g?.letter ?? report?.grade.letter ?? "", pct = g?.pct ?? report?.grade.percent, would = trying && !entries.isEmpty ? report.flatMap { WhatIf.work($0, entries) } : nil
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                let row = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
                row {
                    if let would, let p = would.percent {
                        Text([would.letter, shown(p)].compactMap { $0 }.joined(separator: "  ")).font(.system(.title, design: look.design).weight(.light)).monospacedDigit().foregroundStyle(look.accent).contentTransition(.numericText()).accessibilityIdentifier("would-be")
                        if let b = would.before { Text("from \(shown(b))").font(.subheadline).monospacedDigit().foregroundStyle(look.quiet) }
                    } else {
                        Text(letter.isEmpty ? shown(pct) : letter).font(.system(.largeTitle, design: look.design).weight(.light)).accessibilityIdentifier("grade")
                        if !letter.isEmpty, pct != nil { Text(shown(pct)).monospacedDigit().foregroundStyle(look.quiet).accessibilityLabel("\(shown(pct).dropLast()) percent") }
                    }
                    if !type.isAccessibilitySize { Spacer() }
                    GradeEye().foregroundStyle(look.quiet)
                    if report?.periods.contains(where: { !$0.categories.isEmpty || !$0.items.isEmpty }) == true {
                        Button(trying ? "Done" : "What if") { withAnimation(.snappy) { trying.toggle(); if !trying { entries = [:] } } }.buttonStyle(.bordered).tint(look.accent).accessibilityIdentifier("what-if")
                    }
                }
                if trying {
                    if entries.isEmpty { Text("Tap a score to change it.").font(.footnote).foregroundStyle(look.quiet) }
                    // Dropped scores and the teacher's own factors are not in the report. The extension says the same, by the same half point.
                    else if let b = would?.before, let pct, abs(b - pct) > 0.5 { Text("Schoology says \(shown(pct)) now, by a rule it does not show. Take this as a guide.").font(.footnote).foregroundStyle(look.quiet).accessibilityIdentifier("a-guide") }
                }
                else if let g, Set(g.series.map(\.last)).count > 1 { Steps(series: g.series, color: look.course(course.colorHex)).frame(height: 44).accessibilityElement().accessibilityLabel("Recorded grade, \(shown(g.series.first?.last)) to \(shown(g.series.last?.last))") }
                if !trying, let g { Text([g.period, g.src == "schoology" ? "" : "Entered by you", g.readingDate.map { "read " + $0.formatted(.relative(presentation: .named)) } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ").capitalizedStart).font(.footnote).foregroundStyle(look.quiet) }
            }
        }
    }
    /// The number beside its name, or below it at the largest text sizes, where it would break in the middle.
    private func aside(_ gap: CGFloat) -> AnyLayout { type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: gap)) }
    private func group(_ name: String, _ weight: Double?, _ mark: CourseReport.Mark?, _ items: [CourseReport.Item]) -> some View {
        let head = aside(6)
        return VStack(alignment: .leading, spacing: 6) {
            head {
                Text(name).font(.subheadline.weight(.semibold)); if let weight { Text(shown(weight)).font(.footnote).monospacedDigit().foregroundStyle(look.quiet).accessibilityLabel("worth \(shown(weight))") }
                if !type.isAccessibilitySize { Spacer() }; if let mark, !mark.isEmpty { Text(mark.text).font(.subheadline).monospacedDigit() }
            }
            .padding(.horizontal, 4).accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            if !items.isEmpty { Panel(padding: 0) { VStack(spacing: 0) { ForEach(items) { i in row(i); if i.id != items.last?.id { Rectangle().fill(look.line).frame(height: 0.5).padding(.leading, 14) } } } } }
        }
    }
    private func row(_ i: CourseReport.Item) -> some View {
        let known = model.data.assignments.first { $0.schoologyID == i.assignmentId && $0.schoologyID?.isEmpty == false && $0.deletedAt == nil }, typed = trying ? entries[i.entry] : nil
        return Group {
            if trying { Button { editing = i } label: { line(i, typed) } }
            else if let known { NavigationLink(value: WorkEntry.Ref.assignment(known.id)) { line(i, nil) } }
            else { Button { if let u = page(i) { open(u, i.title) } } label: { line(i, nil) } }
        }
        .buttonStyle(.plain).accessibilityIdentifier("graded-\(i.title)")
    }
    private func page(_ i: CourseReport.Item) -> URL? { i.assignmentId?.isEmpty == false ? URL(string: "https://\(host)/assignment/\(i.assignmentId!)") : address }
    private func line(_ i: CourseReport.Item, _ typed: WhatIf.Entry?) -> some View {
        let row = aside(10)
        return VStack(alignment: .leading, spacing: 4) {
            row {
                VStack(alignment: .leading, spacing: 1) {
                    Text(i.title).lineLimit(3).multilineTextAlignment(.leading)
                    let under = [due(i), i.rubric == true ? "Rubric" : nil].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "); if !under.isEmpty { Text(under).font(.footnote).foregroundStyle(look.quiet) }
                }
                if !type.isAccessibilitySize { Spacer(minLength: 4) }
                if let typed { Text(points(typed.score, typed.max ?? i.max)).monospacedDigit().foregroundStyle(look.accent) }
                else { Text(score(i)).monospacedDigit().foregroundStyle(i.missing == true ? look.danger : i.graded == true ? look.ink : look.quiet) }
            }
            if let c = i.comment, !c.isEmpty { Text(c).font(.subheadline).foregroundStyle(look.quiet).multilineTextAlignment(.leading).padding(.leading, 10).overlay(alignment: .leading) { Rectangle().fill(look.course(course.colorHex)).frame(width: 2) }.accessibilityLabel("Teacher’s comment: \(c)") }
        }
        .padding(.horizontal, 14).padding(.vertical, 9).frame(maxWidth: .infinity, minHeight: 46, alignment: .leading).contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
    /// The day as everywhere else in the app; the report's own words where the work itself is not known.
    private func due(_ i: CourseReport.Item) -> String? {
        guard let a = model.data.assignments.first(where: { $0.schoologyID == i.assignmentId && $0.schoologyID?.isEmpty == false && $0.deletedAt == nil }), let e = model.entry(.assignment(a.id)), e.day != nil else { return i.due }
        return Due.text(e, today: model.today, clock: model.clock)
    }
    private func points(_ s: Double, _ m: Double?) -> String { let f = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...2)); return m.map { "\(s.formatted(f)) / \($0.formatted(f))" } ?? s.formatted(f) }
    private func score(_ i: CourseReport.Item) -> String {
        if let s = i.score { return points(s, i.max) }
        if let e = i.exception, !e.isEmpty { return e }
        if i.missing == true { return "Missing" }; if i.exempt == true { return "Excused" }
        let m = [i.letter ?? "", i.percentShown ?? ""].filter { !$0.isEmpty }.joined(separator: "  "); if !m.isEmpty { return m }
        if i.pending == true { return "Being graded" }
        return i.max.map { "– / " + $0.formatted(.number.precision(.fractionLength(0...2))) } ?? (i.handedIn == true ? "Handed in" : "–")
    }
    private func changes(_ g: CourseGrade) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionTitle(text: "Recent changes").padding(.horizontal, 4)
            Panel { VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(g.changes.reversed().prefix(allChanges ? .max : 3).enumerated()), id: \.offset) { _, c in HStack(alignment: .firstTextBaseline) { VStack(alignment: .leading, spacing: 1) { Text(c.n).lineLimit(2); Text(Date(timeIntervalSince1970: c.at / 1000).formatted(.relative(presentation: .named))).font(.footnote).foregroundStyle(look.quiet) }; Spacer(); Text(c.from.isEmpty ? c.to : "\(c.from) → \(c.to)").monospacedDigit().foregroundStyle(look.quiet) }.font(.subheadline).accessibilityElement(children: .combine) }
                if g.changes.count > 3, !allChanges { Button("All \(g.changes.count)") { withAnimation { allChanges = true } }.font(.subheadline).tint(look.accent).frame(minHeight: 32) }
            } }
        }
    }
}

/// What has been recorded, drawn as steps because that is what it is.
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

private struct ScoreEditor: View {
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    @State private var score = ""
    @State private var max = ""
    @FocusState private var focused: Bool
    var item: CourseReport.Item, entry: WhatIf.Entry?, save: (WhatIf.Entry?) -> Void
    var body: some View {
        NavigationStack {
            Form {
                HStack { TextField("Score", text: $score).keyboardType(.decimalPad).focused($focused).accessibilityIdentifier("try-score"); Text("out of").foregroundStyle(look.quiet); TextField("Points", text: $max).keyboardType(.decimalPad).multilineTextAlignment(.trailing).accessibilityIdentifier("try-max") }.monospacedDigit()
                if entry != nil { Button("Put back the real score") { save(nil); dismiss() } }
            }
            .formScreen(look).navigationTitle(item.title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Try") { if let s = number(score) { save(.init(score: s, max: number(max))) }; dismiss() }.disabled(number(score) == nil || (number(max) ?? 0) <= 0).accessibilityIdentifier("try") }
            }
        }
        .presentationDetents([.height(240), .medium])
        .onAppear { let f = FloatingPointFormatStyle<Double>.number.grouping(.never); score = (entry?.score ?? item.score)?.formatted(f) ?? ""; max = (entry?.max ?? item.max)?.formatted(f) ?? ""; focused = true }
    }
    private func number(_ t: String) -> Double? { (try? FloatingPointFormatStyle<Double>.number.parseStrategy.parse(t.trimmingCharacters(in: .whitespaces))).flatMap { $0.isFinite && $0 >= 0 ? $0 : nil } }
}

// MARK: Updates

struct CourseUpdates: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var live = PageOnScreen<FeedPage>()
    @State private var adding = false
    var school: String, url: String?, open: (URL, String) -> Void
    var body: some View {
        let page = live.page
        VStack(alignment: .leading, spacing: 16) {
        PageState(problem: live.problem, at: live.at, isLoading: live.isLoading, isEmpty: page?.items.isEmpty != false)
        if let page {
            ForEach(page.items) { p in PostCard(post: p, page: url.flatMap(URL.init(string:)), open: open) }
            if let more = page.more, !more.isEmpty, !page.items.isEmpty { Button { Task { await older(more) } } label: { if adding { ProgressView() } else { Text("Earlier updates") } }.font(.subheadline).tint(look.accent).frame(maxWidth: .infinity, minHeight: 44).disabled(adding) }
            if page.items.isEmpty, page.unread == 0, !live.isLoading { Text("No updates.").foregroundStyle(look.quiet).frame(maxWidth: .infinity).padding(.vertical, 20) }
            if page.unread > 0, let u = url.flatMap(URL.init(string:)) { Button("\(page.unread) more on Schoology") { open(u, "Updates") }.font(.subheadline).tint(look.accent).frame(minHeight: 44) }
        }
        }
        .frame(maxWidth: .infinity).task(id: school) { await load(false) }      // on the whole section: a view with nothing in it never appears
    }
    private var name: String { "updates-\(school)" }
    /// The page itself only points at where its updates come from.
    private func load(_ force: Bool) async {
        guard let host = model.data.syncLink?.account.host, !school.isEmpty else { return }
        await live.show(name, "feed", "https://\(host)/course/\(school)/feed?page=0", model.pages, force: force) { $0.found || $0.unread == 0 }
    }
    private func older(_ u: String) async {
        adding = true; defer { adding = false }
        if let more = try? await model.pages.ask("feed", u, FeedPage.self) { live.add { p in let had = Set(p.items.map(\.id)); p.items += more.items.filter { !had.contains($0.id) }; p.more = more.items.isEmpty ? nil : more.more; p.unread += more.unread } }
    }
}

struct PostCard: View {
    @Environment(\.look) private var look
    @Environment(MobileModel.self) private var model
    @State private var whole = false
    @State private var all: WholePost?
    @State private var asking = false
    @State private var talks = false
    var post: FeedPage.Post, page: URL?, saysPlace = false, open: (URL, String) -> Void
    var body: some View {
        let said = post.talk ?? [], links = post.files ?? [], late = (all?.links ?? []).filter { l in !links.contains { $0.url == l.url } }
        VStack(alignment: .leading, spacing: 10) {
        Panel(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) { Text(post.who).font(.subheadline.weight(.semibold)); Spacer(); Text(when).font(.footnote).foregroundStyle(look.quiet) }
                    if saysPlace, let p = post.place, !p.isEmpty { Text(p).font(.footnote).foregroundStyle(look.quiet) }
                    let text = all?.text ?? post.text, long = text.count > 420, more = all == nil && post.whole?.isEmpty == false
                    Text(LinkedText.make(long && !whole ? String(text.prefix(380)).trimmingCharacters(in: .whitespacesAndNewlines) + "…" : text)).textSelection(.enabled)
                    if asking { ProgressView() } else if long || more { Button(whole && !more ? "Less" : "Read all") { if more { Task { await rest() } } else { withAnimation(.snappy) { whole.toggle() } } }.font(.subheadline.weight(.medium)).foregroundStyle(look.accent).buttonStyle(.plain).frame(minHeight: 32) }
                }
                .padding(14)
                ForEach(links + late, id: \.self) { f in ResourceRow(link: ResourceLink(title: f.title, url: f.url)) { if let u = URL(string: f.url) { open(u, f.title) } } }
                if let n = post.pictures, n > 0, let u = page { foot(n == 1 ? "1 picture" : "\(n) pictures", "photo") { open(u, "Updates") }.accessibilityIdentifier("post-pictures") }
                if post.poll == true, let u = address { foot("Open the poll", "chart.bar.doc.horizontal") { open(u, "Updates") } }
                if let n = post.comments, n > 0 { foot(n == 1 ? "1 comment" : "\(n) comments", "bubble.left") { if said.isEmpty { if let u = address { open(u, "Updates") } } else { withAnimation(.snappy) { talks.toggle() } } }.accessibilityIdentifier("post-comments") }
            }
        }
        if talks {
            TalkList(items: said.map { var t = $0; t.depth = ($0.depth ?? 0) + 1; return t }, open: open) { if let u = address { open(u, "Updates") } }
            if let u = address { Button("Reply on Schoology") { open(u, "Updates") }.font(.subheadline).foregroundStyle(look.accent).buttonStyle(.plain).padding(.leading, 16).frame(minHeight: 40) }
        }
        }
    }
    private var address: URL? { post.url.flatMap { $0.isEmpty ? nil : URL(string: $0) } ?? page }
    private func foot(_ t: String, _ symbol: String, _ go: @escaping () -> Void) -> some View { Button(action: go) { Label(t, systemImage: symbol).font(.subheadline).foregroundStyle(look.quiet).padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle()) }.buttonStyle(.plain) }
    /// The list has only the beginning. If the rest does not come, the page itself has it.
    private func rest() async {
        asking = true; defer { asking = false }
        if let u = post.whole, let w = try? await model.pages.ask("whole", u, WholePost.self), w.found, w.text.count >= post.text.count - 4 { withAnimation(.snappy) { all = w; whole = true } } else if let u = address { open(u, "Updates") }
    }
    private var when: String {
        guard let t = post.at else { return post.when ?? "" }; let d = Date(timeIntervalSince1970: t)
        return abs(d.timeIntervalSince(model.now)) < 6 * 86400 ? d.formatted(.relative(presentation: .named)) : model.clock.text(LocalDate(d, zone: model.schoolZone), .dateTime.month(.abbreviated).day())
    }
}

// MARK: Members

struct CourseMembers: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var live = PageOnScreen<MemberPage>()
    @State private var adding = false
    var school: String, url: String?, open: (URL, String) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
        PageState(problem: live.problem, at: live.at, isLoading: live.isLoading, isEmpty: live.page?.items.isEmpty != false)
        if let page = live.page {
            group("Teachers", page.items.filter { $0.admin == true }); group("Students", page.items.filter { $0.admin != true })
            if let more = page.more, !more.isEmpty { Button { Task { await next(more) } } label: { if adding { ProgressView() } else { Text("More members") } }.font(.subheadline).tint(look.accent).frame(maxWidth: .infinity, minHeight: 44).disabled(adding) }
            if page.unread > 0, let u = url.flatMap(URL.init(string:)) { Button("\(page.unread) more on Schoology") { open(u, "Members") }.font(.subheadline).tint(look.accent) }
        }
        }
        .frame(maxWidth: .infinity).task(id: school) { await live.show("members-\(school)", "members", url, model.pages) { $0.found } }
    }
    @ViewBuilder private func group(_ title: String, _ people: [MemberPage.Person]) -> some View {
        if !people.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                SectionTitle(text: title, count: people.count).padding(.horizontal, 4)
                Panel(padding: 0) { VStack(spacing: 0) { ForEach(people) { p in
                    HStack(spacing: 0) {
                        Button { if let u = p.url.flatMap(URL.init(string:)) { open(u, p.name) } } label: { Text(p.name).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle()) }.buttonStyle(.plain)
                        if let m = p.message.flatMap(URL.init(string:)) { Button { open(m, "Message") } label: { Image(systemName: "envelope").foregroundStyle(look.quiet).frame(width: 44, height: 44).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel("Message \(p.name)") }
                    }
                    .padding(.leading, 14).padding(.trailing, 4)
                    if p.id != people.last?.id { Rectangle().fill(look.line).frame(height: 0.5).padding(.leading, 14) }
                } } }
            }
        }
    }
    private func next(_ u: String) async { adding = true; defer { adding = false }; if let more = try? await model.pages.ask("members", u, MemberPage.self) { live.add { p in let had = Set(p.items.map(\.id)); p.items += more.items.filter { !had.contains($0.id) }; p.more = more.more; p.unread += more.unread } } }
}

private extension String {
    /// "read 2 days ago" begins a line as "Read 2 days ago".
    var capitalizedStart: String { prefix(1).uppercased() + dropFirst() }
}
